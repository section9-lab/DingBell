-- Company roles are removed: every member of a company has the same rights.
-- Legacy owner/admin rows used to see every store implicitly, so that access is
-- materialised as normal grants before the role column is normalised.
DROP TRIGGER IF EXISTS member_last_owner_delete;
--> statement-breakpoint
DROP TRIGGER IF EXISTS member_last_owner_update;
--> statement-breakpoint
INSERT OR IGNORE INTO store_grant(organization_id, store_id, member_id, created_at)
SELECT member.organization_id, store.id, member.id, CAST(unixepoch('subsecond')*1000 AS INTEGER)
FROM member
JOIN store ON store.organization_id = member.organization_id
WHERE instr(',' || member.role || ',', ',owner,') > 0
   OR instr(',' || member.role || ',', ',admin,') > 0;
--> statement-breakpoint
UPDATE member SET role = 'member' WHERE role <> 'member';
--> statement-breakpoint
UPDATE invitation SET role = 'member' WHERE role IS NOT NULL AND role <> 'member';
