import { NOW_MS } from '../../platform/database/sql.ts';
export type MemberRole = 'owner' | 'admin' | 'member';
export interface MemberRemoval {
  organizationId: string;
  memberId: string;
  expectedRole: MemberRole;
  actorUserId: string;
  sessionId: string;
}

/**
 * Removes one member with a single statement. Membership is flat, so the only
 * authorization left is a current verified session of an existing member of the
 * same company; roles no longer grant or withhold anything.
 */
export async function removeMember(database: D1Database, input: MemberRemoval) {
  const authorization = `EXISTS (
    SELECT 1 FROM member AS actor
    JOIN user AS caller ON caller.id = actor.user_id
    JOIN session AS login ON login.user_id = actor.user_id
    WHERE actor.organization_id = member.organization_id
      AND actor.user_id = ? AND login.id = ?
      AND login.expires_at > ${NOW_MS}
      AND caller.email_verified = 1
  )`;
  return database.prepare(`DELETE FROM member
    WHERE id = ? AND organization_id = ? AND role = ? AND ${authorization}
    RETURNING id AS memberId, NULL AS role`)
    .bind(input.memberId, input.organizationId, input.expectedRole, input.actorUserId, input.sessionId)
    .first<{ memberId: string; role: MemberRole | null }>();
}
