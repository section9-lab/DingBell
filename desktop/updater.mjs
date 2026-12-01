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

/**
 * Release asset names carry the platform because one release ships one artifact
 * per operating system. Windows installers are per architecture; macOS uses
 * the universal bundle for both Apple Silicon and Intel.
 */
export function releaseArtifactName(version, platform, arch) {
  const normalized = String(version ?? '').replace(/^v/, '');
  if (!/^\d+\.\d+\.\d+$/.test(normalized)) throw new Error('RELEASE_VERSION_INVALID');
  if (platform === 'darwin') return `DingBell-${normalized}-universal-mac.zip`;
  // Windows 10+ ships a single 64-bit x86 installer; Electron 44 dropped 32-bit
  // builds and Windows on ARM runs the x64 package under emulation (`process.arch`
  // still reports `x64`), so no second Windows artifact exists.
  if (platform === 'win32') {
    if (arch !== 'x64') throw new Error('UPDATE_PLATFORM_UNSUPPORTED');
    return `DingBell-${normalized}-x64-win.exe`;
  }
  throw new Error('UPDATE_PLATFORM_UNSUPPORTED');
}

export function selectReleaseAssets(release, platform, arch) {
  const assets = Array.isArray(release?.assets) ? release.assets : [];
  const expected = releaseArtifactName(release?.tag_name, platform, arch);
  const artifact = assets.find(asset => asset?.name === expected);
  const sums = assets.find(asset => asset?.name === SUMS_NAME);
  if (!artifact?.browser_download_url || !sums?.browser_download_url) throw new Error('RELEASE_ASSETS_INCOMPLETE');
  return { artifact, sums };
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

async function fetchSumsText(sums, fetchImpl) {
  const response = await fetchImpl(sums.browser_download_url, {
    headers: { 'User-Agent': 'DingBell-Updater' },
    signal: AbortSignal.timeout(15_000),
  });
  if (!response.ok) throw new Error(`UPDATE_SUMS_${response.status}`);
  return response.text();
}

async function findAppBundle(directory) {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    if (entry.isDirectory() && entry.name.endsWith('.app')) return join(directory, entry.name);
  }
  throw new Error('UPDATE_APP_NOT_FOUND');
}

/**
 * Downloads and verifies the artifact for this platform.
 * macOS returns the staged `.app` bundle; Windows returns the verified installer,
 * which replaces the installation itself once the app has exited.
 */
export async function prepareUpdate(release, directory, options = {}) {
  const platform = options.platform ?? process.platform;
  const arch = options.arch ?? process.arch;
  const fetchImpl = options.fetchImpl ?? fetch;
  const version = versionFromTag(release?.tag_name);
  if (!version) throw new Error('RELEASE_VERSION_INVALID');
  const { artifact, sums } = selectReleaseAssets(release, platform, arch);
  const versionDirectory = join(directory, release.tag_name);
  const artifactPath = join(versionDirectory, artifact.name);
  const sumsText = await fetchSumsText(sums, fetchImpl);
  await downloadFile(artifact.browser_download_url, artifactPath, fetchImpl);
  await verifyDownload(artifactPath, sumsText, artifact.name);
  const resolvedVersion = release.tag_name.replace(/^v/, '');

  if (platform === 'darwin') {
    const stageDirectory = join(versionDirectory, 'app');
    await rm(stageDirectory, { recursive: true, force: true });
    await mkdir(stageDirectory, { recursive: true });
    await promisify(execFile)('unzip', ['-q', '-o', artifactPath, '-d', stageDirectory], { maxBuffer: 1024 * 1024 });
    return { version: resolvedVersion, kind: 'bundle', path: await findAppBundle(stageDirectory) };
  }
  if (platform === 'win32') {
    if (!artifactPath.toLowerCase().endsWith('.exe')) throw new Error('UPDATE_ARTIFACT_INVALID');
    return { version: resolvedVersion, kind: 'installer', path: artifactPath };
  }
  throw new Error('UPDATE_PLATFORM_UNSUPPORTED');
}

function shellQuote(value) {
  return `'${String(value).replace(/'/g, `'\\''`)}'`;
}

function batchQuote(value) {
  return `"${String(value).replace(/"/g, '""')}"`;
}

/**
 * Replaces a macOS app bundle after the running process exits. The script keeps
 * a backup until the new bundle is in place and relaunches the application.
 */
async function installBundle({ source, destination, backupDirectory, pid, platform }) {
  await access(dirname(destination), constants.W_OK);
  await access(source, constants.R_OK | constants.X_OK);
  await mkdir(dirname(backupDirectory), { recursive: true });
  if (platform === 'win32') throw new Error('UPDATE_KIND_MISMATCH');
  const scriptPath = join(dirname(backupDirectory), `install-${Date.now()}.sh`);
  const script = [
    '#!/bin/sh',
    'set -eu',
    `PID=${Number(pid)}`,
    `APP=${shellQuote(destination)}`,
    `STAGING=${shellQuote(source)}`,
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

/**
 * Windows installers (NSIS) replace the installed files themselves, so the
 * helper waits for this process to exit, runs the installer silently, then
 * relaunches the new executable.
 */
async function installInstaller({ source, appExecutable, pid, platform }) {
  if (platform !== 'win32') throw new Error('UPDATE_KIND_MISMATCH');
  await access(source, constants.R_OK | constants.X_OK);
  const scriptPath = join(dirname(source), `install-${Date.now()}.cmd`);
  const script = [
    '@echo off',
    'setlocal',
    `set "PID=${Number(pid)}"`,
    `set "INSTALLER=${batchQuote(source).slice(1, -1)}"`,
    `set "APP=${batchQuote(appExecutable).slice(1, -1)}"`,
    ':wait',
    'tasklist /FI "PID eq %PID%" 2>nul | find "%PID%" >nul',
    'if not errorlevel 1 (',
    '  timeout /t 1 /nobreak >nul',
    '  goto wait',
    ')',
    'timeout /t 2 /nobreak >nul',
    'start "" /wait "%INSTALLER%" /S',
    'start "" "%APP%"',
    'del "%~f0"',
    '',
  ].join('\r\n');
  await writeFile(scriptPath, script, { mode: 0o600 });
  const child = spawn('cmd.exe', ['/c', scriptPath], { detached: true, stdio: 'ignore', windowsHide: true });
  child.unref();
  return scriptPath;
}

/** Schedules the prepared update to run after the current process exits. */
export async function installPreparedUpdate(options) {
  const platform = options.platform ?? process.platform;
  const prepared = options.prepared;
  if (!prepared?.path) throw new Error('UPDATE_NOT_PREPARED');
  if (prepared.kind === 'installer') {
    return installInstaller({
      source: prepared.path,
      appExecutable: options.appExecutable,
      pid: options.pid,
      platform,
    });
  }
  return installBundle({
    source: prepared.path,
    destination: options.destination,
    backupDirectory: options.backupDirectory,
    pid: options.pid,
    platform,
  });
}
