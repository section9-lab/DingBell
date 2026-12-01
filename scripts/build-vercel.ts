import { spawn } from 'node:child_process';
import { resolve } from 'node:path';
import { pnpmCommand } from './pnpm-command.mjs';
const root = resolve(import.meta.dirname, '..');

async function pnpm(args: string[], directory = root) {
  const status = await new Promise<number | null>((done, reject) => {
    const { command, args: commandArgs, shell } = pnpmCommand(args);
    const child = spawn(command, commandArgs, {
      cwd: directory,
      stdio: 'inherit',
      shell,
      env: { ...process.env, DO_NOT_TRACK: '1', VERCEL_TELEMETRY_DISABLED: '1' },
    });
    child.once('error', reject);
    child.once('exit', done);
  });
  if (status !== 0) throw new Error(`pnpm ${args.join(' ')} failed.`);
}

const install = (target: string) => pnpm([
  'install', '--dir', resolve(root, target), '--ignore-workspace',
  '--frozen-lockfile', '--ignore-scripts', '--config.strict-dep-builds=false',
]);

for (const target of ['packages/agent-runtime', 'deploy/vercel', 'deploy/cloudflare']) await install(target);
await pnpm(['run', 'check:types']);
await pnpm(['--dir', 'packages/agent-runtime', 'run', 'check:types']);
await pnpm(['exec', '--', 'tsc', '--noEmit', '-p', 'deploy/vercel/tsconfig.json']);
await pnpm(['run', 'build:node']);
await pnpm(['exec', '--', 'vite', 'build', '--config', 'deploy/vercel/vite.config.ts']);
