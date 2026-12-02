/// <reference types="node" />
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { removeMember } from './membership-api.ts';

test('member removal binds the receipt to the requested member and displayed role', async t => {
  for (const receipt of [{ memberId: 'other', role: null }, { memberId: 'member', role: 'member' }, { success: true }]) {
    const mock = t.mock.method(globalThis, 'fetch', async () => Response.json(receipt));
    await assert.rejects(removeMember('company', 'member', 'member'), { code: 'OPERATION_UNCONFIRMED' });
    mock.mock.restore();
  }
});

test('member removal sends the displayed role and never repeats an uncertain write', async t => {
  const calls: { path: string; body: unknown }[] = [];
  t.mock.method(globalThis, 'fetch', async (path: string, init: RequestInit) => {
    calls.push({ path, body: JSON.parse(String(init.body)) });
    throw new Error('connection closed after commit');
  });
  await assert.rejects(removeMember('c/1', 'm/1', 'owner'), { code: 'OPERATION_UNCONFIRMED' });
  assert.deepEqual(calls, [
    { path: '/api/companies/c%2F1/members/m%2F1/remove', body: { expectedRole: 'owner' } },
  ]);
});
