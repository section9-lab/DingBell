import * as v from 'valibot';
import { request } from './api.ts';

export type MemberRole = 'owner' | 'admin' | 'member';

/** Membership is flat: the only member operation left is removal. */
export async function removeMember(companyId: string, memberId: string, expectedRole: MemberRole) {
  return request(`/api/companies/${encodeURIComponent(companyId)}/members/${encodeURIComponent(memberId)}/remove`,
    v.object({ memberId: v.literal(memberId), role: v.null() }), {
      method: 'POST', body: JSON.stringify({ expectedRole }),
    });
}
