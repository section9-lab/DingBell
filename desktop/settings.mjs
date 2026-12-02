import { existsSync, readFileSync } from 'node:fs';

/**
 * Desktop-only runtime settings that are not secrets.
 *
 * The model-host allowlist is normally a deployment control (`AI_MODEL_ALLOWED_HOSTS`).
 * A desktop install has no deployment operator besides its owner, so the same list can
 * be kept in a small JSON file next to the data directory instead of requiring an
 * environment variable at launch time.
 */
export const SETTINGS_FILE = 'desktop-settings.json';

const HOST_PATTERN = /^([a-z0-9-]+\.)+[a-z]{2,}$/;
// Mirror src/modules/company-model/security.ts: never allow loopback or internal names.
const FORBIDDEN_SUFFIX = /(^|\.)(localhost|local|internal|test|invalid|example)$/;

export function normalizeAllowedHost(value) {
  if (typeof value !== 'string') return undefined;
  const host = value.trim().toLowerCase();
  if (!HOST_PATTERN.test(host) || FORBIDDEN_SUFFIX.test(host)) return undefined;
  return host;
}

/** Accepts an array or a comma-separated string; returns only well-formed hosts. */
export function normalizeAllowedHosts(value) {
  const entries = Array.isArray(value) ? value : typeof value === 'string' ? value.split(',') : [];
  const hosts = [];
  for (const entry of entries) {
    const host = normalizeAllowedHost(entry);
    if (host && !hosts.includes(host)) hosts.push(host);
  }
  return hosts;
}

/**
 * Reads the optional settings file. A missing file is normal; an unreadable or
 * malformed file must not silently widen the allowlist, so it yields no hosts and
 * a diagnostic the caller can log.
 */
export function readDesktopSettings(path) {
  if (!existsSync(path)) return { aiModelAllowedHosts: [], warning: undefined };
  let parsed;
  try {
    parsed = JSON.parse(readFileSync(path, 'utf8'));
  } catch {
    return { aiModelAllowedHosts: [], warning: 'desktop-settings.json is not valid JSON' };
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return { aiModelAllowedHosts: [], warning: 'desktop-settings.json must be a JSON object' };
  }
  const raw = parsed.aiModelAllowedHosts;
  if (raw === undefined) return { aiModelAllowedHosts: [], warning: undefined };
  const entries = Array.isArray(raw) ? raw : typeof raw === 'string' ? raw.split(',') : undefined;
  if (!entries) return { aiModelAllowedHosts: [], warning: 'aiModelAllowedHosts must be a list or string' };
  const hosts = normalizeAllowedHosts(raw);
  const warning = hosts.length === entries.filter(entry => String(entry).trim()).length
    ? undefined
    : 'some aiModelAllowedHosts entries are not valid public hostnames and were ignored';
  return { aiModelAllowedHosts: hosts, warning };
}

/** Turns the settings into the deployment variable the server already validates. */
export function settingsEnvironment(settings, inherited = process.env) {
  const fromFile = settings?.aiModelAllowedHosts ?? [];
  const fromEnv = (inherited.AI_MODEL_ALLOWED_HOSTS ?? '').split(',');
  const hosts = normalizeAllowedHosts([...fromFile, ...fromEnv]);
  return hosts.length ? { AI_MODEL_ALLOWED_HOSTS: hosts.join(',') } : {};
}
