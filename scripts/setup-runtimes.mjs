import { spawn } from 'node:child_process';
import { resolve } from 'node:path';
const root = resolve(import.meta.dirname, '..');
for (const target of ['packages/agent-runtime', 'deploy/cloudflare', 'deploy/vercel']) {
  const status = await new Promise((done, reject) => {
    const child = spawn('pnpm', [
      'install', '--dir', resolve(root, target), '--ignore-workspace',
      '--frozen-lockfile', '--ignore-scripts', '--config.strict-dep-builds=false',
    ], { stdio: 'inherit', env: { ...process.env, npm_config_audit: 'false', npm_config_fund: 'false' } });
    child.once('error', reject);
    child.once('exit', done);
  });
  if (status !== 0) throw new Error(`Runtime installation failed: ${target}`);
}
