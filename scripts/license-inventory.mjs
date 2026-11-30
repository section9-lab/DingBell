import { mkdir, readFile, readdir, writeFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { parseAllDocuments } from 'yaml';

const root = resolve(import.meta.dirname, '..');
const targets = ['.', 'packages/agent-runtime', 'deploy/cloudflare', 'deploy/vercel', 'probes/vercel-native'];
const inventories = [];

function projectLock(text) {
  for (const document of parseAllDocuments(text, { prettyErrors: false }).reverse()) {
    const value = document.toJS();
    if (value?.lockfileVersion && value?.importers && value?.packages) return value;
  }
  throw new Error('No project pnpm-lock.yaml document found.');
}

function packageIdentity(key) {
  const withoutPeers = key.split('(')[0];
  const at = withoutPeers.lastIndexOf('@');
  return { name: withoutPeers.slice(0, at), version: withoutPeers.slice(at + 1) };
}

async function findLicense(targetDirectory, key, name) {
  const direct = resolve(targetDirectory, 'node_modules', name, 'package.json');
  if (existsSync(direct)) return readPackageLicense(direct);
  const pnpmRoot = resolve(targetDirectory, 'node_modules', '.pnpm');
  if (!existsSync(pnpmRoot)) return null;
  const prefix = key.replaceAll('/', '+');
  const candidates = (await readdir(pnpmRoot)).filter(entry => entry === prefix || entry.startsWith(`${prefix}_`));
  for (const candidate of candidates) {
    const path = resolve(pnpmRoot, candidate, 'node_modules', name, 'package.json');
    if (existsSync(path)) return readPackageLicense(path);
  }
  return null;
}

async function readPackageLicense(path) {
  try {
    const parsed = JSON.parse(await readFile(path, 'utf8'));
    return typeof parsed.license === 'string' ? parsed.license : null;
  } catch {
    return null;
  }
}

for (const target of targets) {
  const directory = resolve(root, target);
  const pkg = JSON.parse(await readFile(resolve(directory, 'package.json'), 'utf8'));
  const lock = projectLock(await readFile(resolve(directory, 'pnpm-lock.yaml'), 'utf8'));
  if (lock.lockfileVersion !== '9.0') throw new Error(`Unsupported pnpm lockfile version in ${target}`);
  const importer = lock.importers['.'] ?? {};
  const entries = { ...importer.dependencies, ...importer.devDependencies, ...importer.optionalDependencies };
  for (const [name, version] of Object.entries({ ...pkg.dependencies, ...pkg.devDependencies, ...pkg.optionalDependencies })) {
    if (entries[name]?.specifier !== version) throw new Error(`Direct pnpm lock mismatch: ${target}:${name}@${version}`);
  }
  const packages = [];
  for (const [key, row] of Object.entries(lock.packages)) {
    if (row?.os || row?.cpu || row?.libc) continue; // platform binaries are not installed on this host
    const { name, version } = packageIdentity(key);
    const license = await findLicense(directory, key, name);
    if (!license) continue; // not installed on this platform; license cannot be read here
    const integrity = row?.resolution?.integrity ?? null;
    packages.push({ key, name, version, license, integrity, dev: Boolean(entries[name] === undefined) });
  }
  packages.sort((a, b) => a.key.localeCompare(b.key));
  const missing = packages.filter(row => !row.version || !row.license || !row.integrity);
  const reviewExpressions = [...new Set(packages.map(row => row.license).filter(value => value && /(?:LGPL|MPL|CC-BY|Python)/.test(value)))].sort();
  inventories.push({ target, lockfileVersion: lock.lockfileVersion, packageCount: packages.length, missingMetadata: missing, reviewExpressions, packages });
  if (missing.length) {
    console.error(JSON.stringify({ target, missing: missing.slice(0, 20) }, null, 2));
    process.exitCode = 1;
  }
  console.log(`${target}: ${packages.length} locked packages; review expressions: ${reviewExpressions.join(', ') || 'none'}.`);
}

if (process.argv.includes('--write')) {
  const target = resolve(root, 'dist/compliance');
  await mkdir(target, { recursive: true });
  await writeFile(resolve(target, 'third-party-licenses.json'), JSON.stringify({ schemaVersion: 3, generatedAt: new Date().toISOString(), inventories }, null, 2) + '\n');
  console.log('Wrote all target inventories to dist/compliance/third-party-licenses.json');
}
