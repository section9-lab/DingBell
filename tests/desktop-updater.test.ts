import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { mkdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import {
  isNewerVersion,
  parseSha256Sums,
  prepareUpdate,
  releaseArtifactName,
  selectReleaseAssets,
  verifyDownload,
  versionFromTag,
} from '../desktop/updater.mjs';

test('release tags compare as semantic versions and reject malformed input', () => {
  assert.deepEqual(versionFromTag('v0.1.0'), [0, 1, 0]);
  assert.deepEqual(versionFromTag('1.2.3-beta.1'), [1, 2, 3]);
  assert.equal(versionFromTag('release-1'), undefined);
  assert.equal(isNewerVersion('v0.1.1', '0.1.0'), true);
  assert.equal(isNewerVersion('v0.1.0', '0.1.0'), false);
  assert.equal(isNewerVersion('v0.0.9', '0.1.0'), false);
  assert.equal(isNewerVersion('not-a-version', '0.1.0'), false);
});

test('each platform maps to its own release artifact name', () => {
  assert.equal(releaseArtifactName('v0.1.1', 'darwin', 'arm64'), 'DingBell-0.1.1-universal-mac.zip');
  assert.equal(releaseArtifactName('v0.1.1', 'darwin', 'x64'), 'DingBell-0.1.1-universal-mac.zip');
  assert.equal(releaseArtifactName('v0.1.1', 'win32', 'x64'), 'DingBell-0.1.1-x64-win.exe');
  assert.equal(releaseArtifactName('v0.1.1', 'win32', 'arm64'), 'DingBell-0.1.1-arm64-win.exe');
  assert.throws(() => releaseArtifactName('v0.1.1', 'win32', 'ia32'), /UPDATE_PLATFORM_UNSUPPORTED/);
  assert.throws(() => releaseArtifactName('nightly', 'darwin', 'arm64'), /RELEASE_VERSION_INVALID/);
});

test('release assets resolve per platform and require the checksum file', () => {
  const macZip = { name: 'DingBell-0.1.1-universal-mac.zip', browser_download_url: 'https://example.invalid/mac.zip' };
  const winExe = { name: 'DingBell-0.1.1-x64-win.exe', browser_download_url: 'https://example.invalid/win.exe' };
  const armExe = { name: 'DingBell-0.1.1-arm64-win.exe', browser_download_url: 'https://example.invalid/arm.exe' };
  const sums = { name: 'SHA256SUMS.txt', browser_download_url: 'https://example.invalid/SHA256SUMS.txt' };
  const release = { tag_name: 'v0.1.1', assets: [sums, macZip, winExe, armExe] };
  assert.deepEqual(selectReleaseAssets(release, 'darwin', 'arm64'), { artifact: macZip, sums });
  assert.deepEqual(selectReleaseAssets(release, 'win32', 'x64'), { artifact: winExe, sums });
  assert.deepEqual(selectReleaseAssets(release, 'win32', 'arm64'), { artifact: armExe, sums });
  assert.throws(() => selectReleaseAssets({ tag_name: 'v0.1.1', assets: [macZip] }, 'win32', 'x64'), /RELEASE_ASSETS_INCOMPLETE/);
});

test('checksum verification accepts shasum output and rejects changed bytes', async () => {
  const directory = mkdtempSync(join(tmpdir(), 'dingbell-updater-test-'));
  const name = 'DingBell-0.1.1-universal-mac.zip';
  const path = join(directory, name);
  const bytes = Buffer.from('synthetic release bytes');
  writeFileSync(path, bytes);
  const hash = createHash('sha256').update(bytes).digest('hex');
  const sums = `${hash}  ${name}\n`;
  assert.deepEqual(parseSha256Sums(sums), new Map([[name, hash]]));
  assert.equal(await verifyDownload(path, sums, name), hash);
  await assert.rejects(() => verifyDownload(path, `${'0'.repeat(64)}  ${name}\n`, name), /UPDATE_CHECKSUM_MISMATCH/);
});

test('Windows preparation downloads and verifies the matching installer without unzipping', async () => {
  const directory = mkdtempSync(join(tmpdir(), 'dingbell-updater-win-'));
  const bytes = Buffer.from('synthetic installer bytes');
  const name = 'DingBell-0.1.1-x64-win.exe';
  const hash = createHash('sha256').update(bytes).digest('hex');
  const calls: string[] = [];
  const fetchImpl = async (url: string) => {
    calls.push(url);
    if (url.endsWith('SHA256SUMS.txt')) return new Response(`${hash}  ${name}\n`);
    return new Response(bytes);
  };
  const release = {
    tag_name: 'v0.1.1',
    assets: [
      { name, browser_download_url: 'https://example.invalid/win.exe' },
      { name: 'SHA256SUMS.txt', browser_download_url: 'https://example.invalid/SHA256SUMS.txt' },
    ],
  };
  const prepared = await prepareUpdate(release, directory, { platform: 'win32', arch: 'x64', fetchImpl: fetchImpl as typeof fetch });
  assert.equal(prepared.kind, 'installer');
  assert.equal(prepared.version, '0.1.1');
  assert.equal(prepared.path, join(directory, 'v0.1.1', name));
  assert.deepEqual(calls, ['https://example.invalid/SHA256SUMS.txt', 'https://example.invalid/win.exe']);
  assert.equal(await verifyDownload(prepared.path, `${hash}  ${name}\n`, name), hash);
});

test('Windows preparation rejects a release without the x64 installer', async () => {
  const directory = mkdtempSync(join(tmpdir(), 'dingbell-updater-win-missing-'));
  mkdirSync(join(directory, 'v0.1.1'), { recursive: true });
  const release = {
    tag_name: 'v0.1.1',
    assets: [
      { name: 'DingBell-0.1.1-arm64-win.exe', browser_download_url: 'https://example.invalid/arm.exe' },
      { name: 'SHA256SUMS.txt', browser_download_url: 'https://example.invalid/SHA256SUMS.txt' },
    ],
  };
  await assert.rejects(
    () => prepareUpdate(release, directory, { platform: 'win32', arch: 'x64', fetchImpl: (async () => new Response('')) as typeof fetch }),
    /RELEASE_ASSETS_INCOMPLETE/,
  );
});
