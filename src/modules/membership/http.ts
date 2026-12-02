import { and, eq } from 'drizzle-orm';
import type { Context, Hono } from 'hono';
import * as v from 'valibot';
import { apiError, jsonResponse, type ApplicationEnv } from '../../http.ts';
import { auditedChange } from '../audit/operation.ts';
import { companyFor, configured, limitedBody, recorder, signedIn } from '../identity/http.ts';
import { member } from '../identity/schema.ts';
import { removeMember, type MemberRemoval, type MemberRole } from './storage.ts';

/**
 * Membership is flat: any verified member may remove another member. There is no
 * privileged role, so the former role-change endpoint is gone.
 */
const role = v.picklist(['owner', 'admin', 'member']);
const removeBody = v.strictObject({ expectedRole: role });

async function authorize(c: Context<ApplicationEnv>, input: MemberRemoval) {
  const company = await companyFor(c, input.organizationId, input.actorUserId);
  if (!company) return apiError(c, 'NOT_FOUND', 'The company or member is not available.', 404);
  const target = await c.get('identity').db.select({ role: member.role, userId: member.userId }).from(member)
    .where(and(eq(member.id, input.memberId), eq(member.organizationId, input.organizationId))).get();
  if (!target) return apiError(c, 'NOT_FOUND', 'The company or member is not available.', 404);
  if (target.userId === input.actorUserId) return apiError(c, 'INVALID_REQUEST', 'You cannot remove your own membership.', 400);
  return target.role !== input.expectedRole
    ? apiError(c, 'MEMBER_CHANGED', 'This member changed. Refresh the team before retrying.', 409)
    : null;
}

export function registerMembershipRoutes(app: Hono<ApplicationEnv>) {
  app.post('/api/companies/:companyId/members/:memberId/remove', configured, limitedBody, signedIn, async c => {
    const parsed = v.safeParse(removeBody, await c.req.json().catch(() => null));
    if (!parsed.success) return apiError(c, 'INVALID_REQUEST', 'Provide the displayed role of the member you are removing.', 400);
    const input: MemberRemoval = {
      organizationId: c.req.param('companyId'), memberId: c.req.param('memberId'), expectedRole: parsed.output.expectedRole as MemberRole,
      actorUserId: c.get('identitySession').user.id, sessionId: c.get('identitySession').session.id,
    };
    const rejected = await authorize(c, input);
    if (rejected) return rejected;
    const record = recorder(c, 'member.remove', input.actorUserId, input.organizationId, {
      targetMemberId: input.memberId, beforeRole: input.expectedRole, afterRole: null,
    });
    const result = await auditedChange(record, async () => {
      const changed = await removeMember(c.env.DB!, input);
      if (!changed) return apiError(c, 'MEMBER_CHANGED', 'The member or its authorization changed. Refresh the team before retrying.', 409);
      return jsonResponse(c, changed);
    });
    return result.auditComplete ? result.response : apiError(c, 'OPERATION_UNCONFIRMED', 'The member change may have completed. Refresh the team to confirm.', 503, result.response);
  });
}
