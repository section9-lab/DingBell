/**
 * Resolves a pnpm invocation that works on every CI platform.
 *
 * Windows has no `pnpm` executable on PATH, only the `pnpm.cmd` shim, and
 * `spawn('pnpm')` fails with ENOENT there. When the script runs through a pnpm
 * script, `npm_execpath` already points at the real pnpm binary, so that is
 * preferred: no shell interpolation and identical behaviour everywhere.
 */
export function pnpmCommand(args) {
  const execPath = process.env.npm_execpath;
  if (execPath) return { command: execPath, args, shell: false };
  if (process.platform === 'win32') return { command: 'pnpm.cmd', args, shell: true };
  return { command: 'pnpm', args, shell: false };
}
