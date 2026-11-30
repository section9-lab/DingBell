import { execFile, spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { constants } from 'node:fs';
import { access, chmod, mkdir, readdir, rm, writeFile } from 'node:fs/promises';
import { createReadStream, createWriteStream } from 'node:fs';
import { basename, dirname, join } from 'node:path';
import { Readable } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import { promisify } from 'node:util';

export const UPDATE_REPOSITORY = 'section9-lab/DingBell';
export const RELEASES_URL = `https://github.com/${UPDATE_REPOSITORY}/releases`;
const API_URL = `https://api.github.com/repos/${UPDATE_REPOSITORY}/releases/latest`;
const ZIP_NAME = /^DingBell-\d+\.\d+\.\d+-universal-mac\.zip$/;
const SUMS_NAME = 'SHA256SUMS.txt';

/** Parses `v1.2.3` / `1.2.3` into a comparable tuple; pre-release suffixes are ignored. */
export function versionFromTag(tag) {
  const match = /^v?(\d+)\.(\d+)\.(\d+)(?:[-+].*)?$/.exec(String(tag ?? '').trim());
  return match ? [Number(match[1]), Number(match[2]), Number(match[3])] : undefined;
}

export function isNewerVersion(candidate, current) {
  const next = versionFromTag(candidate);
  const old = versionFromTag(current);
  if (!next || !old) return false;
  for (let index = 0; index < next.length; index += 1) {
    if (next[index] > old[index]) return true;
    if (next[index] < old[index]) return false;
  }
  return false;
}

export function parseSha256Sums(text) {
  const sums = new Map();
  for (const line of String(text).split(/\r?\n/)) {
    const match = /^([0-9a-f]{64})\s+\*?(.+)$/i.exec(line.trim());
    if (!match) continue;
    sums.set(basename(match[2].trim()), match[1].toLowerCase());
  }
  return sums;
}

export function selectReleaseAssets(release) {
  const assets = Array.isArray(release?.assets) ? release.assets : [];
  const zip = assets.find(asset => ZIP_NAME.test(asset?.name ?? ''));
  const sums = assets.find(asset => asset?.name === SUMS_NAME);
  if (!zip?.browser_download_url || !sums?.browser_download_url) throw new Error('RELEASE_ASSETS_INCOMPLETE');
  return { zip, sums };
}

export async function fetchLatestRelease(fetchImpl = fetch) {
  const response = await fetchImpl(API_URL, {
    headers: { Accept: 'application/vnd.github+json', 'User-Agent': 'DingBell-Updater' },
    signal: AbortSignal.timeout(15_000),
  });
  if (!response.ok) throw new Error(`RELEASE_FETCH_${response.status}`);
  return response.json();
}

async function downloadFile(url, destination, fetchImpl) {
  const response = await fetchImpl(url, {
    headers: { 'User-Agent': 'DingBell-Updater' },
    signal: AbortSignal.timeout(180_000),
  });
  if (!response.ok || !response.body) throw new Error(`UPDATE_DOWNLOAD_${response.status}`);
  await mkdir(dirname(destination), { recursive: true });
  await pipeline(Readable.fromWeb(response.body), createWriteStream(destination));
}

async function sha256File(path) {
  const hash = createHash('sha256');
  for await (const chunk of createReadStream(path)) hash.update(chunk);
  return hash.digest('hex');
}

export async function verifyDownload(path, sumsText, assetName) {
  const expected = parseSha256Sums(sumsText).get(basename(assetName));
  if (!expected) throw new Error('UPDATE_CHECKSUM_MISSING');
  const actual = await sha256File(path);
  if (actual !== expected) throw new Error('UPDATE_CHECKSUM_MISMATCH');
  return actual;
}

async function run(command, args) {
  await promisify(execFile)(command, args, { maxBuffer: 1024 * 1024 });
}

async function findAppBundle(directory) {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    if (entry.isDirectory() && entry.name.endsWith('.app')) return join(directory, entry.name);
  }
  throw new Error('UPDATE_APP_NOT_FOUND');
}

/** Downloads and verifies the release ZIP, then stages the new app bundle under `directory`. */
export async function prepareUpdate(release, directory, fetchImpl = fetch) {
  const version = versionFromTag(release?.tag_name);
  if (!version) throw new Error('RELEASE_VERSION_INVALID');
  const { zip, sums } = selectReleaseAssets(release);
  const versionDirectory = join(directory, release.tag_name);
  const zipPath = join(versionDirectory, zip.name);
  const stageDirectory = join(versionDirectory, 'app');
  await rm(stageDirectory, { recursive: true, force: true });
  await mkdir(stageDirectory, { recursive: true });

  const sumsResponse = await fetchImpl(sums.browser_download_url, {
    headers: { 'User-Agent': 'DingBell-Updater' },
    signal: AbortSignal.timeout(15_000),
  });
  if (!sumsResponse.ok) throw new Error(`UPDATE_SUMS_${sumsResponse.status}`);
  const sumsText = await sumsResponse.text();
  await downloadFile(zip.browser_download_url, zipPath, fetchImpl);
  await verifyDownload(zipPath, sumsText, zip.name);
  await run('unzip', ['-q', '-o', zipPath, '-d', stageDirectory]);
  const stagingApp = await findAppBundle(stageDirectory);
  return { version: release.tag_name.replace(/^v/, ''), stagingApp };
}

function shellQuote(value) {
  return `'${String(value).replace(/'/g, `'\\''`)}'`;
}

/**
 * Replaces a macOS app bundle after the running process exits. The script keeps
 * a backup until the new bundle is in place and relaunches the application.
 */
export async function installPreparedUpdate({ stagingApp, destination, backupDirectory, pid }) {
  await access(dirname(destination), constants.W_OK);
  await access(stagingApp, constants.R_OK | constants.X_OK);
  await mkdir(dirname(backupDirectory), { recursive: true });
  const scriptPath = join(dirname(backupDirectory), `install-${Date.now()}.sh`);
  const script = [
    '#!/bin/sh',
    'set -eu',
    `PID=${Number(pid)}`,
    `APP=${shellQuote(destination)}`,
    `STAGING=${shellQuote(stagingApp)}`,
    `BACKUP=${shellQuote(backupDirectory)}`,
    'while kill -0 "$PID" 2>/dev/null; do sleep 0.2; done',
    'sleep 0.5',
    'rm -rf "$BACKUP"',
    'mv "$APP" "$BACKUP"',
    'if ditto "$STAGING" "$APP"; then',
    '  rm -rf "$BACKUP"',
    '  rm -rf "$STAGING"',
    '  open "$APP"',
    'else',
    '  rm -rf "$APP"',
    '  mv "$BACKUP" "$APP"',
    '  exit 1',
    'fi',
    '',
  ].join('\n');
  await writeFile(scriptPath, script, { mode: 0o700 });
  await chmod(scriptPath, 0o700);
  const child = spawn('/bin/sh', [scriptPath], { detached: true, stdio: 'ignore' });
  child.unref();
  return scriptPath;
}
