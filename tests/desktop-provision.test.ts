import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { chmodSync, mkdtempSync, readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { test } from 'node:test';
import { verifyPassword } from 'better-auth/crypto';
import {
  desktopOwnerExists,
  provisionDesktopOwner,
  readDesktopSecrets,
} from '../src/platform/node/desktop.ts';
import { SqliteDatabase, migrateSqlite } from '../src/platform/node/database.ts';

const migrations = resolve(import.meta.dirname, '..', 'migrations');

function temporaryDirectory() {
  return mkdtempSync(join(tmpdir(), 'dingbell-desktop-test-'));
}

function count(dataDirectory: string, table: string) {
  const database = new DatabaseSync(join(dataDirectory, 'business.sqlite'), { readOnly: true });
  try {
    return Number((database.prepare(`SELECT COUNT(*) AS count FROM ${table}`).get() as { count: number }).count);
  } finally {
    database.close();
  }
}

test('desktop secrets are generated once with owner-only permissions and reused verbatim', () => {
  const directory = temporaryDirectory();
  const path = join(directory, 'desktop-secrets.json');
  assert.equal(statSync(path, { throwIfNoEntry: false }), undefined);
  const created = readDesktopSecrets(path);
  assert.equal(statSync(path).mode & 0o777, 0o600);
  assert.equal(created.BETTER_AUTH_SECRET.length, 64);
  const keys = JSON.parse(created.STORE_CREDENTIAL_KEYS) as Record<string, string>;
  assert.equal(Buffer.from(keys.v1!, 'base64').length, 32);
  assert.equal(created.STORE_CREDENTIAL_ACTIVE_KEY, 'v1');
  assert.deepEqual(readDesktopSecrets(path), created);

  writeFileSync(path, '{"BETTER_AUTH_SECRET":"short"}', { mode: 0o600 });
  chmodSync(path, 0o600);
  assert.throws(() => readDesktopSecrets(path), /DESKTOP_SECRETS_INVALID/);
});

test('the first desktop owner is provisioned with a verified account and one workspace', async () => {
  const dataDirectory = temporaryDirectory();
  assert.equal(desktopOwnerExists(dataDirectory), false);
  const owner = await provisionDesktopOwner({
    dataDirectory,
    migrationsDirectory: migrations,
    input: { email: 'Owner@DingBell.Local', name: '店主', password: 'DingBell-local-2026!', workspaceName: '我的工作区' },
  });
  assert.equal(desktopOwnerExists(dataDirectory), true);
  assert.equal(count(dataDirectory, 'user'), 1);
  assert.equal(count(dataDirectory, 'organization'), 1);
  assert.equal(count(dataDirectory, 'member'), 1);
  assert.equal(count(dataDirectory, 'account'), 1);
  // The three preset reply policies make the workspace usable before any store exists.
  assert.equal(count(dataDirectory, 'reply_policy'), 3);

  const database = new DatabaseSync(join(dataDirectory, 'business.sqlite'), { readOnly: true });
  try {
    const user = database.prepare('SELECT id,email,email_verified AS verified FROM user').get() as { id: string; email: string; verified: number };
    assert.equal(user.email, 'owner@dingbell.local');
    assert.equal(user.verified, 1);
    assert.equal(user.id, owner.userId);
    const member = database.prepare('SELECT organization_id AS organizationId,user_id AS userId,role FROM member').get() as { organizationId: string; userId: string; role: string };
    assert.equal(member.organizationId, owner.organizationId);
    assert.equal(member.userId, owner.userId);
    assert.equal(member.role, 'member');
    const password = (database.prepare("SELECT password FROM account WHERE provider_id='credential'").get() as { password: string }).password;
    assert.equal(await verifyPassword({ hash: password, password: 'DingBell-local-2026!' }), true);
    assert.equal(await verifyPassword({ hash: password, password: 'wrong-password' }), false);
  } finally {
    database.close();
  }

  // A second run must not create a second identity or overwrite the first.
  await assert.rejects(provisionDesktopOwner({
    dataDirectory,
    migrationsDirectory: migrations,
    input: { email: 'other@dingbell.local', name: '他人', password: 'DingBell-local-2026!', workspaceName: '另一个工作区' },
  }), /DESKTOP_ALREADY_PROVISIONED/);
  assert.equal(count(dataDirectory, 'user'), 1);
});

test('an existing desktop database adopts the squashed baseline ledger without replaying schema', async () => {
  const dataDirectory = temporaryDirectory();
  const database = new SqliteDatabase(join(dataDirectory, 'business.sqlite'));
  try {
    await migrateSqlite(database, migrations);
    database.sqlite.prepare('INSERT INTO organization (id,name,slug,created_at) VALUES (?,?,?,?)')
      .run('legacy-org', 'Legacy', 'legacy', 1);
    const baseline = readdirSync(migrations).filter(name => name.startsWith('0000_baseline_')).sort();
    assert.equal(baseline.length, 4);
    database.sqlite.exec("DELETE FROM dingbell_migrations WHERE name LIKE '0000_baseline_%'");
    database.sqlite.prepare('INSERT INTO dingbell_migrations VALUES (?,?)')
      .run('0091_product_sync_state.sql', 'legacy-ledger');

    await migrateSqlite(database, migrations);

    assert.deepEqual(
      database.sqlite.prepare("SELECT name FROM dingbell_migrations WHERE name LIKE '0000_baseline_%' ORDER BY name").all().map(row => row.name),
      baseline,
    );
    for (const name of baseline) {
      const hash = createHash('sha256').update(readFileSync(join(migrations, name), 'utf8')).digest('hex');
      const recorded = database.sqlite.prepare('SELECT sha256 FROM dingbell_migrations WHERE name=?').get(name) as { sha256: string };
      assert.equal(recorded.sha256, hash);
    }
    const legacy = database.sqlite.prepare("SELECT id FROM organization WHERE id='legacy-org'").get() as { id: string } | undefined;
    assert.equal(legacy?.id, 'legacy-org');
    assert.deepEqual(database.sqlite.prepare('PRAGMA foreign_key_check').all(), []);
  } finally {
    database.sqlite.close();
  }
});

test('desktop provisioning rejects input the hosted sign-up would reject', async () => {
  const dataDirectory = temporaryDirectory();
  const valid = { email: 'owner@dingbell.local', name: '店主', password: 'DingBell-local-2026!', workspaceName: '我的工作区' };
  const cases: [Partial<typeof valid>, RegExp][] = [
    [{ email: 'not-an-email' }, /DESKTOP_INVALID_EMAIL/],
    [{ name: '   ' }, /DESKTOP_INVALID_NAME/],
    [{ password: 'short' }, /DESKTOP_INVALID_PASSWORD/],
    [{ workspaceName: '' }, /DESKTOP_INVALID_WORKSPACE/],
  ];
  for (const [override, pattern] of cases) {
    await assert.rejects(provisionDesktopOwner({
      dataDirectory, migrationsDirectory: migrations, input: { ...valid, ...override },
    }), pattern);
  }
  assert.equal(desktopOwnerExists(dataDirectory), false);
});
