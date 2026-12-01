import { spawn } from 'node:child_process';
import { resolve } from 'node:path';
import { pnpmCommand } from './pnpm-command.mjs';
const root = resolve(import.meta.dirname, '..');
for (const target of ['packages/agent-runtime', 'deploy/cloudflare', 'deploy/vercel']) {
  const status = await new Promise((done, reject) => {
    const { command, args, shell } = pnpmCommand([
      'install', '--dir', resolve(root, target), '--ignore-workspace',
      '--frozen-lockfile', '--ignore-scripts', '--config.strict-dep-builds=false',
    ]);
    const child = spawn(command, args, {
      stdio: 'inherit', shell,
      env: { ...process.env, npm_config_audit: 'false', npm_config_fund: 'false' },
    });
    child.once('error', reject);
    child.once('exit', done);
  });
  if (status !== 0) throw new Error(`Runtime installation failed: ${target}`);
}
