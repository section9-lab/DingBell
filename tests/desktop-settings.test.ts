import assert from 'node:assert/strict';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import {
  normalizeAllowedHost,
  normalizeAllowedHosts,
  readDesktopSettings,
  settingsEnvironment,
} from '../desktop/settings.mjs';

test('only well-formed public hostnames are accepted', () => {
  assert.equal(normalizeAllowedHost('amr-link.open-design.ai'), 'amr-link.open-design.ai');
  assert.equal(normalizeAllowedHost('  Gateway.Customer.COM  '), 'gateway.customer.com');
  assert.equal(normalizeAllowedHost('https://gateway.customer.com/v1'), undefined);
  assert.equal(normalizeAllowedHost('gateway.customer.com/v1'), undefined);
  assert.equal(normalizeAllowedHost('10.0.0.8'), undefined);
  assert.equal(normalizeAllowedHost('localhost'), undefined);
  assert.equal(normalizeAllowedHost('secret.internal'), undefined);
  assert.equal(normalizeAllowedHost('gateway.internal.example'), undefined);
  assert.equal(normalizeAllowedHost('*.customer.com'), undefined);
});

test('host lists accept arrays and comma-separated strings with duplicates removed', () => {
  assert.deepEqual(normalizeAllowedHosts(['A.a-company.com', 'b.a-company.com', 'a.a-company.com']), ['a.a-company.com', 'b.a-company.com']);
  assert.deepEqual(normalizeAllowedHosts('one.example.org, two.example.org ,bad.internal'), ['one.example.org', 'two.example.org']);
  assert.deepEqual(normalizeAllowedHosts(undefined), []);
});

test('a missing settings file is not an error', () => {
  const directory = mkdtempSync(join(tmpdir(), 'dingbell-settings-'));
  const settings = readDesktopSettings(join(directory, 'desktop-settings.json'));
  assert.deepEqual(settings, { aiModelAllowedHosts: [], warning: undefined });
});

test('malformed settings never widen the allowlist', () => {
  const directory = mkdtempSync(join(tmpdir(), 'dingbell-settings-bad-'));
  const invalid = join(directory, 'invalid.json');
  writeFileSync(invalid, '{not json');
  assert.deepEqual(readDesktopSettings(invalid).aiModelAllowedHosts, []);
  assert.match(String(readDesktopSettings(invalid).warning), /not valid JSON/);

  const wrongType = join(directory, 'wrong-type.json');
  writeFileSync(wrongType, JSON.stringify({ aiModelAllowedHosts: 42 }));
  assert.deepEqual(readDesktopSettings(wrongType).aiModelAllowedHosts, []);
  assert.match(String(readDesktopSettings(wrongType).warning), /list or string/);

  const mixed = join(directory, 'mixed.json');
  writeFileSync(mixed, JSON.stringify({ aiModelAllowedHosts: ['ok.example.org', 'nope internal'] }));
  const settings = readDesktopSettings(mixed);
  assert.deepEqual(settings.aiModelAllowedHosts, ['ok.example.org']);
  assert.match(String(settings.warning), /ignored/);
});

test('only the allowlist variable is injected into the server environment', () => {
  assert.deepEqual(settingsEnvironment({ aiModelAllowedHosts: ['gw.example.org'] }, {}), { AI_MODEL_ALLOWED_HOSTS: 'gw.example.org' });
  assert.deepEqual(
    settingsEnvironment({ aiModelAllowedHosts: ['file.example.org'] }, { AI_MODEL_ALLOWED_HOSTS: 'env.example.org' }),
    { AI_MODEL_ALLOWED_HOSTS: 'file.example.org,env.example.org' },
  );
  assert.deepEqual(settingsEnvironment({ aiModelAllowedHosts: [] }, {}), {});
  assert.deepEqual(settingsEnvironment(undefined, { AI_MODEL_ALLOWED_HOSTS: 'internal, ok.example.org' }), { AI_MODEL_ALLOWED_HOSTS: 'ok.example.org' });
});
