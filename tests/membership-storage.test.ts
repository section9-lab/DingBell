import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { test } from 'node:test';
import { URL } from 'node:url';
import { Miniflare } from 'miniflare';
import { removeMember, type MemberRemoval } from '../src/modules/membership/storage.ts';
import { applyMigrations } from './fixtures/migrations.ts';

function database() {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  const folder = new URL('../migrations/', import.meta.url);
  for (const file of readdirSync(folder).filter(file => file.endsWith('.sql')).sort()) db.exec(readFileSync(new URL(file, folder), 'utf8'));
  db.exec(`INSERT INTO user (id,name,email,email_verified,created_at,updated_at) VALUES
    ('alice','Alice','alice@example.invalid',1,1,1),
    ('bob','Bob','bob@example.invalid',1,1,1),
    ('staff','Staff','staff@example.invalid',1,1,1);
    INSERT INTO organization (id,name,slug,created_at) VALUES ('company','Company','company',1),('other','Other','other',1);
    INSERT INTO member (id,organization_id,user_id,role,created_at) VALUES
    ('alice-member','company','alice','owner',1),
    ('staff-member','company','staff','member',1),
    ('other-member','other','bob','owner',1);`);
  return db;
}

test('roles no longer protect a member from removal', () => {
  const db = database();
  try {
    // Legacy owner rows can be removed: the last-owner guard was dropped with roles.
    assert.doesNotThrow(() => db.exec("DELETE FROM member WHERE id='alice-member'"));
    assert.equal(db.prepare("SELECT count(*) AS count FROM member WHERE organization_id='company'").get()!.count, 1);
  } finally { db.close(); }
});

test('a legacy owner can be demoted without a last-owner error', () => {
  const db = database();
  try {
    assert.doesNotThrow(() => db.exec("UPDATE member SET role='member' WHERE id='alice-member'"));
    assert.equal(db.prepare("SELECT role FROM member WHERE id='alice-member'").get()!.role, 'member');
  } finally { db.close(); }
});

test('removing a member preserves the completed invitation receipt', () => {
  const db = database();
  try {
    db.exec("INSERT INTO invitation_flow (invitation_id,organization_id,member_id,accepting_user_id,completed_at,created_at) VALUES ('completed-invite','company','staff-member','staff',1,1)");
    assert.doesNotThrow(() => db.exec("DELETE FROM member WHERE id='staff-member'"));
    assert.equal(db.prepare("SELECT completed_at FROM invitation_flow WHERE invitation_id='completed-invite'").get()!.completed_at, 1);
  } finally { db.close(); }
});

test('membership audit fields are nullable for existing events and record the actual change', () => {
  const db = database();
  try {
    db.exec("INSERT INTO identity_audit_event (id,request_id,action,outcome,created_at) VALUES ('old','old-request','auth.sign_in','succeeded',1)");
    const old = db.prepare('SELECT target_member_id,before_role,after_role FROM identity_audit_event WHERE id=?').get('old');
    assert.deepEqual({ ...old }, { target_member_id: null, before_role: null, after_role: null });
    db.exec("INSERT INTO identity_audit_event (id,request_id,action,outcome,created_at,target_member_id,before_role,after_role) VALUES ('change','change-request','member.remove','succeeded',1,'staff-member','member',NULL)");
    const event = db.prepare('SELECT target_member_id,before_role,after_role FROM identity_audit_event WHERE id=?').get('change');
    assert.deepEqual({ ...event }, { target_member_id: 'staff-member', before_role: 'member', after_role: null });
  } finally { db.close(); }
});

test('real D1 removes any member whose actor session is current and verified', { timeout: 30_000 }, async context => {
  const mf = new Miniflare({ modules: true, script: 'export default {fetch(){return new Response("fixture")}}',
    compatibilityDate: '2026-06-01', d1Databases: { DB: crypto.randomUUID() } });
  context.after(() => mf.dispose());
  const db = await mf.getD1Database('DB');
  await applyMigrations(db);
  for (const race of ['valid', 'session-revoked', 'session-expired', 'email-unverified', 'expected-role-stale', 'cross-company'] as const) {
    await context.test(race, async () => {
      const company = `remove-${race}`;
      await db.prepare('INSERT INTO organization (id,name,slug,created_at) VALUES (?,?,?,1)').bind(company, company, company).run();
      for (const [name, role] of [['actor', 'member'], ['target', 'member']]) {
        const id = `${company}-${name}`;
        await db.prepare('INSERT INTO user (id,name,email,email_verified) VALUES (?,?,?,1)').bind(id, name, `${id}@example.invalid`).run();
        await db.prepare('INSERT INTO member (id,organization_id,user_id,role,created_at) VALUES (?,?,?,?,1)').bind(id, company, id, role).run();
      }
      const actor = `${company}-actor`;
      const target = `${company}-target`;
      const session = `${actor}-session`;
      await db.prepare('INSERT INTO session (id,token,user_id,expires_at,created_at,updated_at) VALUES (?,?,?,?,1,1)').bind(session, session, actor, Date.now() + 60_000).run();
      const input: MemberRemoval = { organizationId: company, memberId: target, actorUserId: actor, sessionId: session, expectedRole: 'member' };
      if (race === 'session-revoked') await db.prepare('DELETE FROM session WHERE id=?').bind(session).run();
      if (race === 'session-expired') await db.prepare('UPDATE session SET expires_at=1 WHERE id=?').bind(session).run();
      if (race === 'email-unverified') await db.prepare('UPDATE user SET email_verified=0 WHERE id=?').bind(actor).run();
      if (race === 'expected-role-stale') await db.prepare("UPDATE member SET role='admin' WHERE id=?").bind(target).run();
      const scoped = race === 'cross-company' ? { ...input, organizationId: 'other-company' } : input;
      const changed = await removeMember(db as unknown as D1Database, scoped);
      if (race === 'valid') {
        assert.deepEqual(changed, { memberId: target, role: null });
        assert.equal(await db.prepare('SELECT count(*) AS count FROM member WHERE id=?').bind(target).first('count'), 0);
      } else {
        assert.equal(changed, null);
        assert.equal(await db.prepare('SELECT count(*) AS count FROM member WHERE id=?').bind(target).first('count'), 1);
      }
    });
  }
});
