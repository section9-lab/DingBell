import { randomUUID } from 'node:crypto';
import { chmodSync, existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { hashPassword } from 'better-auth/crypto';
import { SqliteDatabase, migrateSqlite } from './database.ts';
import { seedPresetPolicies } from '../../modules/reply-policies/presets.ts';

/**
 * Desktop packaging support for the standalone Node build.
 *
 * The Electron shell owns no business logic: it generates the installation
 * secrets once, provisions the first local owner without an email provider,
 * and then starts the regular Node server against the app's data directory.
 */

export const desktopSecretsFile = 'desktop-secrets.json';

export interface DesktopSecrets {
  BETTER_AUTH_SECRET: string;
  STORE_CREDENTIAL_KEYS: string;
  STORE_CREDENTIAL_ACTIVE_KEY: string;
}

export interface DesktopOwnerInput {
  email: string;
  name: string;
  password: string;
  workspaceName: string;
}

export interface DesktopOwner {
  userId: string;
  organizationId: string;
}

const maximumEmail = 254;const maximumName = 200;
const maximumWorkspace = 100;
const minimumPassword = 8;
const maximumPassword = 128;
// Local installs never send mail; the address is only the sign-in identifier.
const emailPattern = /^[^@\s<>]+@[^@\s<>]+\.[^@\s<>]+$/;

function randomHex(bytes: number) {
  const value = crypto.getRandomValues(new Uint8Array(bytes));
  return Array.from(value, byte => byte.toString(16).padStart(2, '0')).join('');
}

function randomBase64(bytes: number) {
  return btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(bytes))));
}

function configuredSecrets(value: unknown): DesktopSecrets | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
  const record = value as Record<string, unknown>;
  const secret = record.BETTER_AUTH_SECRET;
  const keys = record.STORE_CREDENTIAL_KEYS;
  const active = record.STORE_CREDENTIAL_ACTIVE_KEY;
  if (typeof secret !== 'string' || secret.length < 32) return null;
  if (typeof keys !== 'string' || typeof active !== 'string' || !active) return null;
  try {
    const parsed: unknown = JSON.parse(keys);
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return null;
    const key = (parsed as Record<string, unknown>)[active];
    if (typeof key !== 'string' || Buffer.from(key, 'base64').length !== 32) return null;
  } catch {
    return null;
  }
  return { BETTER_AUTH_SECRET: secret, STORE_CREDENTIAL_KEYS: keys, STORE_CREDENTIAL_ACTIVE_KEY: active };
}

/**
 * Reads or creates the per-install secrets. Losing this file invalidates
 * sessions and makes saved store credentials unreadable, so it is written once
 * with owner-only permissions and never regenerated in place.
 */
export function readDesktopSecrets(path: string): DesktopSecrets {
  if (existsSync(path)) {
    let parsed: unknown;
    try {
      parsed = JSON.parse(readFileSync(path, 'utf8'));
    } catch (error) {
      throw new Error('DESKTOP_SECRETS_UNREADABLE', { cause: error });
    }
    const secrets = configuredSecrets(parsed);
    if (!secrets) throw new Error('DESKTOP_SECRETS_INVALID');
    return secrets;
  }
  const secrets: DesktopSecrets = {
    BETTER_AUTH_SECRET: randomHex(32),
    STORE_CREDENTIAL_KEYS: JSON.stringify({ v1: randomBase64(32) }),
    STORE_CREDENTIAL_ACTIVE_KEY: 'v1',
  };
  mkdirSync(resolve(path, '..'), { recursive: true, mode: 0o700 });
  writeFileSync(path, `${JSON.stringify(secrets, null, 2)}\n`, { mode: 0o600 });
  chmodSync(path, 0o600);
  return secrets;
}

/** True when this data directory already holds an account (not just an empty schema). */
export function desktopOwnerExists(dataDirectory: string): boolean {
  const path = join(resolve(dataDirectory), 'business.sqlite');
  if (!existsSync(path)) return false;
  let database: DatabaseSync | undefined;
  try {
    database = new DatabaseSync(path, { readOnly: true });
    const table = database.prepare("SELECT 1 AS present FROM sqlite_master WHERE type='table' AND name='user'").get();
    if (!table) return false;
    return Number((database.prepare('SELECT COUNT(*) AS count FROM user').get() as { count: number }).count) > 0;
  } catch {
    return false;
  } finally {
    database?.close();
  }
}

function ownerInput(input: DesktopOwnerInput): DesktopOwnerInput {
  const email = typeof input?.email === 'string' ? input.email.trim().toLowerCase() : '';
  const name = typeof input?.name === 'string' ? input.name.trim() : '';
  const workspaceName = typeof input?.workspaceName === 'string' ? input.workspaceName.trim() : '';
  const password = typeof input?.password === 'string' ? input.password : '';
  if (!emailPattern.test(email) || email.length > maximumEmail) throw new Error('DESKTOP_INVALID_EMAIL');
  if (!name || name.length > maximumName) throw new Error('DESKTOP_INVALID_NAME');
  if (!workspaceName || workspaceName.length > maximumWorkspace) throw new Error('DESKTOP_INVALID_WORKSPACE');
  if (password.length < minimumPassword || password.length > maximumPassword) throw new Error('DESKTOP_INVALID_PASSWORD');
  return { email, name, password, workspaceName };
}

/**
 * Creates the first local owner plus their single workspace.
 *
 * Email verification is skipped on purpose: a desktop installation has no mail
 * provider, and the account is created on the machine that runs it. Everything
 * else mirrors the hosted bootstrap (verified owner, owner membership, preset
 * reply policies) so the workspace is immediately usable.
 */
export async function provisionDesktopOwner(options: {
  dataDirectory: string;
  migrationsDirectory: string;
  input: DesktopOwnerInput;
}): Promise<DesktopOwner> {
  const input = ownerInput(options.input);
  const directory = resolve(options.dataDirectory);
  mkdirSync(directory, { recursive: true, mode: 0o700 });
  const database = new SqliteDatabase(join(directory, 'business.sqlite'));
  try {
    await migrateSqlite(database, options.migrationsDirectory);
    const existing = Number((database.sqlite.prepare('SELECT COUNT(*) AS count FROM user').get() as { count: number }).count);
    if (existing > 0) throw new Error('DESKTOP_ALREADY_PROVISIONED');
    const userId = randomUUID();
    const organizationId = randomUUID();
    const passwordHash = await hashPassword(input.password);
    const now = Date.now();
    database.sqlite.exec('BEGIN IMMEDIATE');
    try {
      database.sqlite.prepare('INSERT INTO user (id,name,email,email_verified,created_at,updated_at) VALUES (?,?,?,1,?,?)')
        .run(userId, input.name, input.email, now, now);
      database.sqlite.prepare('INSERT INTO organization (id,name,slug,created_at) VALUES (?,?,?,?)')
        .run(organizationId, input.workspaceName, `desktop-${userId.slice(0, 8)}`, now);
      database.sqlite.prepare('INSERT INTO account (id,account_id,provider_id,user_id,password,created_at,updated_at) VALUES (?,?,?,?,?,?,?)')
        .run(randomUUID(), userId, 'credential', userId, passwordHash, now, now);
      database.sqlite.prepare('INSERT INTO member (id,organization_id,user_id,role,created_at) VALUES (?,?,?,?,?)')
        .run(randomUUID(), organizationId, userId, 'member', now);
      database.sqlite.exec('COMMIT');
    } catch (error) {
      database.sqlite.exec('ROLLBACK');
      throw new Error('DESKTOP_PROVISION_FAILED', { cause: error });
    }
    await seedPresetPolicies(database, organizationId, userId, randomUUID());
    return { userId, organizationId };
  } finally {
    database.close();
  }
}
