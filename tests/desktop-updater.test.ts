import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import {
  isNewerVersion,
  parseSha256Sums,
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

test('release assets require both the universal zip and its checksum file', () => {
  const zip = { name: 'DingBell-0.1.1-universal-mac.zip', browser_download_url: 'https://example.invalid/app.zip' };
  const sums = { name: 'SHA256SUMS.txt', browser_download_url: 'https://example.invalid/SHA256SUMS.txt' };
  assert.deepEqual(selectReleaseAssets({ tag_name: 'v0.1.1', assets: [sums, zip] }), { zip, sums });
  assert.throws(() => selectReleaseAssets({ tag_name: 'v0.1.1', assets: [zip] }), /RELEASE_ASSETS_INCOMPLETE/);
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
