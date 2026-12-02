/**
 * Company membership helpers shared by the browser and the server.
 *
 * DingBell has no privileged company role: every verified member of a company can
 * invite colleagues and manage the same settings. `member.role` is still stored
 * because better-auth owns that column, but it is always written as `member`.
 * Legacy rows may still hold `owner`/`admin`, so parsing must keep working.
 */

/** The only role written by this application. */
export const MEMBER_ROLE = 'member';

export function parseRoles(value: string): string[] {
  return value
    .split(',')
    .map((role) => role.trim())
    .filter(Boolean);
}

export function hasRole(value: string, ...allowed: readonly string[]): boolean {
  if (!allowed.length) return false;
  const roles = new Set(parseRoles(value));
  return allowed.some((role) => roles.has(role));
}

/**
 * Every member manages the company. The argument is intentionally ignored so
 * call sites stay explicit that they already proved membership.
 */
export function canManageCompany(_value?: string): boolean {
  return true;
}
