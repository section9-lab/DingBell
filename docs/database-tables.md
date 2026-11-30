# DingBell 当前数据库表、用途与字段清单

统计口径：`0085_remove_legacy_ai_budget.sql` 执行后的最终结构。

- 普通业务/认证表：78 张。
- FTS5 搜索虚表：1 张。
- D1 内部表：`_cf_METADATA`、`d1_migrations`，不计入业务表。
- `PK` = 主键，`FK` = 外键。

## 身份、组织与权限

### 1. `user`

用途：登录用户。

字段：
- `id`：`TEXT` (PK)
- `name`：`TEXT`
- `email`：`TEXT`
- `email_verified`：`INTEGER`
- `image`：`TEXT`
- `created_at`：`INTEGER`
- `updated_at`：`INTEGER`

```sql
CREATE TABLE `user` (
	`id` text PRIMARY KEY NOT NULL,
	`name` text NOT NULL,
	`email` text NOT NULL,
	`email_verified` integer DEFAULT false NOT NULL,
	`image` text,
	`created_at` integer DEFAULT (cast(unixepoch('subsecond') * 1000 as integer)) NOT NULL,
	`updated_at` integer DEFAULT (cast(unixepoch('subsecond') * 1000 as integer)) NOT NULL
)
```

### 2. `session`

用途：登录会话与当前公司。

字段：
- `id`：`TEXT` (PK)
- `expires_at`：`INTEGER`
- `token`：`TEXT`
- `created_at`：`INTEGER`
- `updated_at`：`INTEGER`
- `ip_address`：`TEXT`
- `user_agent`：`TEXT`
- `user_id`：`TEXT` (FK)
- `active_organization_id`：`TEXT`

外键：
- `user_id` → `user.id`，删除时 `CASCADE`

```sql
CREATE TABLE `session` (
	`id` text PRIMARY KEY NOT NULL,
	`expires_at` integer NOT NULL,
	`token` text NOT NULL,
	`created_at` integer DEFAULT (cast(unixepoch('subsecond') * 1000 as integer)) NOT NULL,
	`updated_at` integer NOT NULL,
	`ip_address` text,
	`user_agent` text,
	`user_id` text NOT NULL,
	`active_organization_id` text,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
)
```

### 3. `account`

用途：Better Auth 的密码或第三方登录账号。

字段：
- `id`：`TEXT` (PK)
- `account_id`：`TEXT`
- `provider_id`：`TEXT`
- `user_id`：`TEXT` (FK)
- `access_token`：`TEXT`
- `refresh_token`：`TEXT`
- `id_token`：`TEXT`
- `access_token_expires_at`：`INTEGER`
- `refresh_token_expires_at`：`INTEGER`
- `scope`：`TEXT`
- `password`：`TEXT`
- `created_at`：`INTEGER`
- `updated_at`：`INTEGER`

外键：
- `user_id` → `user.id`，删除时 `CASCADE`

```sql
CREATE TABLE `account` (
	`id` text PRIMARY KEY NOT NULL,
	`account_id` text NOT NULL,
	`provider_id` text NOT NULL,
	`user_id` text NOT NULL,
	`access_token` text,
	`refresh_token` text,
	`id_token` text,
	`access_token_expires_at` integer,
	`refresh_token_expires_at` integer,
	`scope` text,
	`password` text,
	`created_at` integer DEFAULT (cast(unixepoch('subsecond') * 1000 as integer)) NOT NULL,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
)
```

### 4. `verification`

用途：邮箱验证、密码重置等一次性令牌。

字段：
- `id`：`TEXT` (PK)
- `identifier`：`TEXT`
- `value`：`TEXT`
- `expires_at`：`INTEGER`
- `created_at`：`INTEGER`
- `updated_at`：`INTEGER`

```sql
CREATE TABLE `verification` (
	`id` text PRIMARY KEY NOT NULL,
	`identifier` text NOT NULL,
	`value` text NOT NULL,
	`expires_at` integer NOT NULL,
	`created_at` integer DEFAULT (cast(unixepoch('subsecond') * 1000 as integer)) NOT NULL,
	`updated_at` integer DEFAULT (cast(unixepoch('subsecond') * 1000 as integer)) NOT NULL
)
```

### 5. `organization`

用途：技术租户/工作区，用于隔离账号、成员和业务数据；不是业务“公司”。

字段：
- `id`：`TEXT` (PK)
- `name`：`TEXT`
- `slug`：`TEXT`
- `logo`：`TEXT`
- `created_at`：`INTEGER`
- `metadata`：`TEXT`

```sql
CREATE TABLE `organization` (
	`id` text PRIMARY KEY NOT NULL,
	`name` text NOT NULL,
	`slug` text NOT NULL,
	`logo` text,
	`created_at` integer NOT NULL,
	`metadata` text
)
```

### 6. `member`

用途：用户在工作区中的成员身份与角色。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `user_id`：`TEXT` (FK)
- `role`：`TEXT`
- `created_at`：`INTEGER`

外键：
- `user_id` → `user.id`，删除时 `CASCADE`
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE `member` (
	`id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`user_id` text NOT NULL,
	`role` text DEFAULT 'member' NOT NULL,
	`created_at` integer NOT NULL,
	FOREIGN KEY (`organization_id`) REFERENCES `organization`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
)
```

### 7. `invitation`

用途：工作区成员邀请。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `email`：`TEXT`
- `role`：`TEXT`
- `status`：`TEXT`
- `expires_at`：`INTEGER`
- `created_at`：`INTEGER`
- `inviter_id`：`TEXT` (FK)

外键：
- `inviter_id` → `user.id`，删除时 `CASCADE`
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE `invitation` (
	`id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`email` text NOT NULL,
	`role` text,
	`status` text DEFAULT 'pending' NOT NULL,
	`expires_at` integer NOT NULL,
	`created_at` integer DEFAULT (cast(unixepoch('subsecond') * 1000 as integer)) NOT NULL,
	`inviter_id` text NOT NULL,
	FOREIGN KEY (`organization_id`) REFERENCES `organization`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`inviter_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
)
```

### 8. `invitation_flow`

用途：邀请流程状态。

字段：
- `invitation_id`：`TEXT` (PK)
- `organization_id`：`TEXT`
- `member_id`：`TEXT`
- `registration_user_id`：`TEXT`
- `accepting_user_id`：`TEXT`
- `completed_at`：`INTEGER`
- `created_at`：`INTEGER`

```sql
CREATE TABLE `invitation_flow` (
	`invitation_id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`member_id` text NOT NULL,
	`registration_user_id` text,
	`accepting_user_id` text,
	`completed_at` integer,
	`created_at` integer NOT NULL
)
```

### 9. `identity_audit_event`

用途：登录、邀请、成员等身份操作审计。

字段：
- `id`：`TEXT` (PK)
- `request_id`：`TEXT`
- `action`：`TEXT`
- `outcome`：`TEXT`
- `actor_user_id`：`TEXT`
- `organization_id`：`TEXT`
- `created_at`：`INTEGER`
- `target_member_id`：`TEXT`
- `before_role`：`TEXT`
- `after_role`：`TEXT`

```sql
CREATE TABLE `identity_audit_event` (
	`id` text PRIMARY KEY NOT NULL,
	`request_id` text NOT NULL,
	`action` text NOT NULL,
	`outcome` text NOT NULL,
	`actor_user_id` text,
	`organization_id` text,
	`created_at` integer NOT NULL
, `target_member_id` text, `before_role` text, `after_role` text)
```

### 10. `rate_limit`

用途：持久化限流计数。

字段：
- `id`：`TEXT` (PK)
- `key`：`TEXT`
- `count`：`INTEGER`
- `last_request`：`INTEGER`

```sql
CREATE TABLE `rate_limit` (
	`id` text PRIMARY KEY NOT NULL,
	`key` text NOT NULL,
	`count` integer NOT NULL,
	`last_request` integer NOT NULL
)
```

## 公司与 AI 模型

### 11. `company_settings`

用途：工作区设置，例如时区。

字段：
- `organization_id`：`TEXT` (PK/FK)
- `time_zone`：`TEXT`
- `version`：`INTEGER`
- `updated_at`：`INTEGER`

外键：
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE `company_settings` (
	`organization_id` text PRIMARY KEY NOT NULL,
	`time_zone` text NOT NULL,
	`version` integer NOT NULL,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`organization_id`) REFERENCES `organization`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "company_settings_version_valid" CHECK(typeof("company_settings"."version")='integer' AND "company_settings"."version" BETWEEN 1 AND 9007199254740991)
)
```

### 12. `company_settings_audit_event`

用途：工作区设置变更审计。

字段：
- `id`：`TEXT` (PK)
- `request_id`：`TEXT`
- `organization_id`：`TEXT`
- `actor_user_id`：`TEXT`
- `outcome`：`TEXT`
- `from_version`：`INTEGER`
- `to_version`：`INTEGER`
- `before_time_zone`：`TEXT`
- `requested_time_zone`：`TEXT`
- `created_at`：`INTEGER`

```sql
CREATE TABLE `company_settings_audit_event` (
	`id` text PRIMARY KEY NOT NULL,
	`request_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`actor_user_id` text NOT NULL,
	`outcome` text NOT NULL,
	`from_version` integer NOT NULL,
	`to_version` integer,
	`before_time_zone` text NOT NULL,
	`requested_time_zone` text NOT NULL,
	`created_at` integer NOT NULL
)
```

### 13. `company_ai_model_revision`

用途：AI 模型配置版本。

字段：
- `organization_id`：`TEXT` (PK/FK)
- `revision`：`INTEGER` (PK)
- `base_url`：`TEXT`
- `model`：`TEXT`
- `key_version`：`TEXT`
- `nonce`：`TEXT`
- `ciphertext`：`TEXT`
- `execution`：`TEXT`
- `created_at`：`INTEGER`
- `provider`：`TEXT`
- `api`：`TEXT`
- `auth_type`：`TEXT`

外键：
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE company_ai_model_revision (
  organization_id TEXT NOT NULL REFERENCES organization(id) ON DELETE CASCADE,
  revision INTEGER NOT NULL CHECK(revision>0),
  base_url TEXT NOT NULL,
  model TEXT NOT NULL,
  key_version TEXT NOT NULL,
  nonce TEXT NOT NULL,
  ciphertext TEXT NOT NULL,
  execution TEXT CHECK(execution IS NULL OR json_valid(execution)),
  created_at INTEGER NOT NULL, provider TEXT NOT NULL DEFAULT 'custom', api TEXT NOT NULL DEFAULT 'openai-completions', auth_type TEXT NOT NULL DEFAULT 'api_key'
  CHECK(auth_type IN ('api_key','oauth')),
  PRIMARY KEY(organization_id,revision)
)
```

### 14. `company_ai_model_credential`

用途：AI 模型凭证密文。

字段：
- `organization_id`：`TEXT` (PK/FK)
- `provider`：`TEXT` (PK)
- `auth_type`：`TEXT`
- `credential_version`：`INTEGER`
- `key_version`：`TEXT`
- `nonce`：`TEXT`
- `ciphertext`：`TEXT`
- `expires_at`：`INTEGER`
- `account_label`：`TEXT`
- `created_at`：`INTEGER`
- `updated_at`：`INTEGER`

外键：
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE company_ai_model_credential (
  organization_id TEXT NOT NULL REFERENCES organization(id) ON DELETE CASCADE,
  provider TEXT NOT NULL,
  auth_type TEXT NOT NULL CHECK(auth_type IN ('api_key','oauth')),
  credential_version INTEGER NOT NULL CHECK(credential_version>0),
  key_version TEXT NOT NULL,
  nonce TEXT NOT NULL,
  ciphertext TEXT NOT NULL,
  expires_at INTEGER,
  account_label TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY(organization_id,provider)
)
```

### 15. `company_ai_model_auth_session`

用途：AI 模型 OAuth 设备授权会话。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `provider`：`TEXT`
- `status`：`TEXT`
- `device_code_key_version`：`TEXT`
- `device_code_nonce`：`TEXT`
- `device_code_ciphertext`：`TEXT`
- `user_code`：`TEXT`
- `verification_uri`：`TEXT`
- `interval_seconds`：`INTEGER`
- `expires_at`：`INTEGER`
- `next_poll_at`：`INTEGER`
- `failure_code`：`TEXT`
- `created_at`：`INTEGER`
- `updated_at`：`INTEGER`

外键：
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE company_ai_model_auth_session (
  id TEXT PRIMARY KEY,
  organization_id TEXT NOT NULL REFERENCES organization(id) ON DELETE CASCADE,
  provider TEXT NOT NULL,
  status TEXT NOT NULL CHECK(status IN ('pending','complete','failed','expired')),
  device_code_key_version TEXT NOT NULL,
  device_code_nonce TEXT NOT NULL,
  device_code_ciphertext TEXT NOT NULL,
  user_code TEXT NOT NULL,
  verification_uri TEXT NOT NULL,
  interval_seconds INTEGER NOT NULL CHECK(interval_seconds BETWEEN 1 AND 60),
  expires_at INTEGER NOT NULL,
  next_poll_at INTEGER NOT NULL,
  failure_code TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)
```

### 16. `company_ai_model_test`

用途：AI 模型连通性测试结果。

字段：
- `organization_id`：`TEXT` (PK/FK)
- `revision`：`INTEGER`
- `attempt_id`：`TEXT`
- `status`：`TEXT`
- `tested_at`：`INTEGER`
- `next_test_at`：`INTEGER`
- `failure_code`：`TEXT`
- `provider_status`：`INTEGER`

外键：
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE company_ai_model_test (
  organization_id TEXT PRIMARY KEY REFERENCES organization(id) ON DELETE CASCADE,
  revision INTEGER NOT NULL,
  attempt_id TEXT NOT NULL,
  status TEXT NOT NULL CHECK(status IN ('pending','passed','failed')),
  tested_at INTEGER NOT NULL,
  next_test_at INTEGER NOT NULL
, failure_code TEXT
  CHECK(failure_code IS NULL OR failure_code IN ('credentials_unavailable','url_rejected','unauthorized','forbidden','not_found','request_rejected','rate_limited','provider_unavailable','redirect_refused','timed_out','network_error','invalid_response','output_limit','tool_call_missing','tool_call_invalid','test_failed')), provider_status INTEGER
  CHECK(provider_status IS NULL OR (typeof(provider_status)='integer' AND provider_status BETWEEN 100 AND 599)))
```

### 17. `company_ai_model_audit`

用途：AI 模型配置操作审计。

字段：
- `id`：`TEXT` (PK)
- `request_id`：`TEXT`
- `organization_id`：`TEXT` (FK)
- `actor_user_id`：`TEXT`
- `action`：`TEXT`
- `revision`：`INTEGER`
- `outcome`：`TEXT`
- `created_at`：`INTEGER`

外键：
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE company_ai_model_audit (
  id TEXT PRIMARY KEY,
  request_id TEXT NOT NULL,
  organization_id TEXT NOT NULL REFERENCES organization(id) ON DELETE CASCADE,
  actor_user_id TEXT NOT NULL,
  action TEXT NOT NULL CHECK(action IN ('save','test')),
  revision INTEGER NOT NULL,
  outcome TEXT NOT NULL,
  created_at INTEGER NOT NULL
)
```

### 18. `company_ai_reception_default`

用途：工作区级 AI 接待默认开关。

字段：
- `organization_id`：`TEXT` (PK/FK)
- `enabled`：`INTEGER`
- `updated_at`：`INTEGER`
- `updated_by`：`TEXT`

外键：
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE `company_ai_reception_default` (
	`organization_id` text PRIMARY KEY NOT NULL,
	`enabled` integer NOT NULL,
	`updated_at` integer NOT NULL,
	`updated_by` text NOT NULL,
	CONSTRAINT "company_ai_reception_default_enabled_valid" CHECK(`enabled` IN (0,1)),
	CONSTRAINT "company_ai_reception_default_time_valid" CHECK(typeof(`updated_at`)='integer' AND `updated_at` BETWEEN 0 AND 8640000000000000),
	FOREIGN KEY (`organization_id`) REFERENCES `organization`(`id`) ON UPDATE no action ON DELETE cascade
)
```

## 店铺与授权

### 19. `store`

用途：商店/店铺，是商品、订单、会话和同步的业务归属。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `name`：`TEXT`
- `platform`：`TEXT`
- `platform_store_id`：`TEXT`
- `status`：`TEXT`
- `revision`：`INTEGER`
- `credential_version`：`INTEGER`
- `credential_key_version`：`TEXT`
- `credential_nonce`：`TEXT`
- `credential_ciphertext`：`TEXT`
- `capabilities`：`TEXT`
- `checked_at`：`INTEGER`
- `expires_at`：`INTEGER`
- `check_token`：`TEXT`
- `check_until`：`INTEGER`
- `next_check_at`：`INTEGER`
- `created_at`：`INTEGER`
- `updated_at`：`INTEGER`
- `outbound_enabled`：`INTEGER`

外键：
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE `store` (
	`id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`name` text NOT NULL,
	`platform` text DEFAULT 'ozon' NOT NULL,
	`platform_store_id` text NOT NULL,
	`status` text DEFAULT 'unverified' NOT NULL,
	`revision` integer DEFAULT 1 NOT NULL,
	`credential_version` integer DEFAULT 1 NOT NULL,
	`credential_key_version` text,
	`credential_nonce` text,
	`credential_ciphertext` text,
	`capabilities` text,
	`checked_at` integer,
	`expires_at` integer,
	`check_token` text,
	`check_until` integer,
	`next_check_at` integer,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL, outbound_enabled integer NOT NULL DEFAULT 0 CONSTRAINT store_outbound_enabled_valid CHECK(outbound_enabled IN (0,1)),
	FOREIGN KEY (`organization_id`) REFERENCES `organization`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "store_platform_valid" CHECK("store"."platform" = 'ozon'),
	CONSTRAINT "store_status_valid" CHECK("store"."status" IN ('unverified','verified','partial','attention','paused','disconnected')),
	CONSTRAINT "store_revision_positive" CHECK("store"."revision" > 0 AND "store"."credential_version" > 0),
	CONSTRAINT "store_credential_envelope_complete" CHECK(("store"."credential_key_version" IS NULL AND "store"."credential_nonce" IS NULL AND "store"."credential_ciphertext" IS NULL)
    OR ("store"."credential_key_version" IS NOT NULL AND "store"."credential_nonce" IS NOT NULL AND "store"."credential_ciphertext" IS NOT NULL)),
	CONSTRAINT "store_capabilities_json" CHECK("store"."capabilities" IS NULL OR json_valid("store"."capabilities"))
)
```

### 20. `store_grant`

用途：成员对单个店铺的细粒度授权。

字段：
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (PK/FK)
- `member_id`：`TEXT` (PK/FK)
- `created_at`：`INTEGER`

外键：
- `member_id` → `member.id`，删除时 `CASCADE`
- `organization_id` → `member.organization_id`，删除时 `CASCADE`
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE `store_grant` (
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`member_id` text NOT NULL,
	`created_at` integer NOT NULL,
	PRIMARY KEY(`store_id`, `member_id`),
	FOREIGN KEY (`store_id`,`organization_id`) REFERENCES `store`(`id`,`organization_id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`member_id`,`organization_id`) REFERENCES `member`(`id`,`organization_id`) ON UPDATE no action ON DELETE cascade
)
```

### 21. `store_audit_event`

用途：店铺操作审计。

字段：
- `id`：`TEXT` (PK)
- `request_id`：`TEXT`
- `organization_id`：`TEXT`
- `store_id`：`TEXT`
- `actor_user_id`：`TEXT`
- `action`：`TEXT`
- `outcome`：`TEXT`
- `target_member_id`：`TEXT`
- `from_revision`：`INTEGER`
- `to_revision`：`INTEGER`
- `created_at`：`INTEGER`

```sql
CREATE TABLE `store_audit_event` (
	`id` text PRIMARY KEY NOT NULL,
	`request_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`actor_user_id` text,
	`action` text NOT NULL,
	`outcome` text NOT NULL,
	`target_member_id` text,
	`from_revision` integer,
	`to_revision` integer,
	`created_at` integer NOT NULL
)
```

### 22. `store_change_revision`

用途：店铺实时推送使用的变更版本。

字段：
- `store_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `revision`：`INTEGER`
- `message_status_revision`：`INTEGER`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE store_change_revision (
 store_id TEXT PRIMARY KEY NOT NULL,organization_id TEXT NOT NULL,revision INTEGER NOT NULL DEFAULT 1 CHECK(revision BETWEEN 1 AND 9007199254740991),
 message_status_revision INTEGER NOT NULL DEFAULT 0 CHECK(message_status_revision BETWEEN 0 AND 9007199254740991),
 FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE
)
```

### 23. `store_push_endpoint`

用途：Ozon Push 回调端点配置。

字段：
- `store_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `endpoint_id`：`TEXT`
- `revision`：`INTEGER`
- `generation`：`INTEGER`
- `mode`：`TEXT`
- `seller_id`：`TEXT`
- `observed_seller_id`：`TEXT`
- `secret_hash`：`TEXT`
- `key_version`：`TEXT`
- `nonce`：`TEXT`
- `ciphertext`：`TEXT`
- `last_ping_at`：`INTEGER`
- `last_received_at`：`INTEGER`
- `last_simulation_at`：`INTEGER`
- `last_processed_at`：`INTEGER`
- `cutover_at`：`INTEGER`
- `created_at`：`INTEGER`
- `updated_at`：`INTEGER`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE store_push_endpoint (
 store_id TEXT PRIMARY KEY NOT NULL, organization_id TEXT NOT NULL, endpoint_id TEXT NOT NULL UNIQUE,
 revision INTEGER NOT NULL CHECK(revision>0),generation INTEGER NOT NULL CHECK(generation>0),
 mode TEXT NOT NULL CHECK(mode IN ('prepared','active','paused')),seller_id TEXT,observed_seller_id TEXT,
 secret_hash TEXT NOT NULL,key_version TEXT NOT NULL,nonce TEXT NOT NULL,ciphertext TEXT NOT NULL,
 last_ping_at INTEGER,last_received_at INTEGER,last_simulation_at INTEGER,last_processed_at INTEGER,cutover_at INTEGER,
 created_at INTEGER NOT NULL,updated_at INTEGER NOT NULL,
 FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE
)
```

## 同步与 Ozon Push

### 24. `store_coordinator`

用途：店铺级同步协调、租约和 fence。

字段：
- `store_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `fence`：`INTEGER`
- `lease_source`：`TEXT`
- `lease_token`：`TEXT`
- `lease_until`：`INTEGER`
- `commit_token`：`TEXT`
- `blocked_until`：`INTEGER`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE "store_coordinator" (
 store_id text PRIMARY KEY NOT NULL, organization_id text NOT NULL, fence integer NOT NULL DEFAULT 0,
 lease_source text, lease_token text, lease_until integer, commit_token text, blocked_until integer,
 FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE,
 CONSTRAINT store_coordinator_fence_valid CHECK(fence>=0),
 CONSTRAINT store_coordinator_lease_complete CHECK((lease_source IS NULL AND lease_token IS NULL AND lease_until IS NULL)
 OR (lease_source IS NOT NULL AND lease_source IN ('chat','products','fbs_postings','fbo_postings','fbp_postings') AND lease_token IS NOT NULL AND lease_until IS NOT NULL))
)
```

### 25. `store_sync_source`

用途：聊天、商品、FBS、FBO、FBP 同步源状态。

字段：
- `store_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `source`：`TEXT` (PK)
- `enabled`：`INTEGER`
- `epoch`：`INTEGER`
- `credential_version`：`INTEGER`
- `due_at`：`INTEGER`
- `last_success_at`：`INTEGER`
- `last_error`：`TEXT`
- `failures`：`INTEGER`
- `last_attempt_at`：`INTEGER`
- `updated_at`：`INTEGER`

外键：
- `store_id` → `store_coordinator.store_id`，删除时 `CASCADE`
- `organization_id` → `store_coordinator.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE "store_sync_source" (
 store_id text NOT NULL, organization_id text NOT NULL, source text NOT NULL, enabled integer NOT NULL DEFAULT 0,
 epoch integer NOT NULL DEFAULT 0, credential_version integer, due_at integer NOT NULL, last_success_at integer,
 last_error text, failures integer NOT NULL DEFAULT 0, last_attempt_at integer, updated_at integer NOT NULL,
 PRIMARY KEY(store_id,source),FOREIGN KEY(store_id,organization_id) REFERENCES "store_coordinator"(store_id,organization_id) ON DELETE CASCADE,
 CONSTRAINT store_sync_source_valid CHECK(source IN ('chat','products','fbs_postings','fbo_postings','fbp_postings')),
 CONSTRAINT store_sync_source_counters_valid CHECK(epoch>=0 AND failures>=0)
)
```

### 26. `sync_cursor`

用途：聊天 discovery/backfill/incremental 游标。

字段：
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (PK/FK)
- `source`：`TEXT` (FK)
- `thread_id`：`TEXT` (PK)
- `stream`：`TEXT` (PK)
- `conversation_id`：`TEXT` (FK)
- `cursor`：`TEXT`
- `recent_cursors`：`TEXT`
- `revision`：`INTEGER`
- `due_at`：`INTEGER`
- `completed`：`INTEGER`

外键：
- `conversation_id` → `conversation.id`，删除时 `CASCADE`
- `organization_id` → `conversation.organization_id`，删除时 `CASCADE`
- `store_id` → `conversation.store_id`，删除时 `CASCADE`
- `store_id` → `store_sync_source.store_id`，删除时 `CASCADE`
- `organization_id` → `store_sync_source.organization_id`，删除时 `CASCADE`
- `source` → `store_sync_source.source`，删除时 `CASCADE`

```sql
CREATE TABLE "sync_cursor" (
 organization_id text NOT NULL, store_id text NOT NULL, source text NOT NULL DEFAULT 'chat', thread_id text NOT NULL,
 stream text NOT NULL, conversation_id text, cursor text, recent_cursors text NOT NULL DEFAULT '[]', revision integer NOT NULL DEFAULT 0,
 due_at integer NOT NULL, completed integer NOT NULL DEFAULT 0,
 PRIMARY KEY(store_id,stream,thread_id),
 FOREIGN KEY(store_id,organization_id,source) REFERENCES "store_sync_source"(store_id,organization_id,source) ON DELETE CASCADE,
 FOREIGN KEY(conversation_id,organization_id,store_id) REFERENCES conversation(id,organization_id,store_id) ON DELETE CASCADE,
 CONSTRAINT sync_cursor_source_valid CHECK(source='chat'),
 CONSTRAINT sync_cursor_history_valid CHECK(json_valid(recent_cursors) AND json_type(recent_cursors)='array' AND json_array_length(recent_cursors)<=8),
 CONSTRAINT sync_cursor_revision_valid CHECK(revision>=0),
 CONSTRAINT sync_cursor_stream_valid CHECK((stream='discovery' AND thread_id='' AND conversation_id IS NULL) OR (stream IN ('backfill','incremental') AND thread_id<>'' AND conversation_id IS NOT NULL))
)
```

### 27. `product_sync_cursor`

用途：商品列表与详情同步游标。

字段：
- `store_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `epoch`：`INTEGER`
- `generation`：`INTEGER`
- `cursor`：`TEXT`
- `revision`：`INTEGER`
- `recent_cursors`：`TEXT`
- `due_at`：`INTEGER`
- `last_kind`：`TEXT`
- `last_completed_at`：`INTEGER`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE `product_sync_cursor` (
	`store_id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`epoch` integer NOT NULL,
	`generation` integer DEFAULT 1 NOT NULL,
	`cursor` text DEFAULT '' NOT NULL,
	`revision` integer DEFAULT 0 NOT NULL,
	`recent_cursors` text DEFAULT '[]' NOT NULL,
	`due_at` integer NOT NULL,
	`last_kind` text DEFAULT 'details' NOT NULL,
	`last_completed_at` integer,
	FOREIGN KEY (`store_id`,`organization_id`) REFERENCES `store`(`id`,`organization_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "product_cursor_counters_valid" CHECK("product_sync_cursor"."epoch">0 AND "product_sync_cursor"."generation">0 AND "product_sync_cursor"."revision">=0),
	CONSTRAINT "product_cursor_history_valid" CHECK(json_valid("product_sync_cursor"."recent_cursors") AND json_type("product_sync_cursor"."recent_cursors")='array' AND json_array_length("product_sync_cursor"."recent_cursors")<=8),
	CONSTRAINT "product_cursor_kind_valid" CHECK("product_sync_cursor"."last_kind" IN ('list','details'))
)
```

### 28. `posting_history_sync`

用途：包裹历史补录任务。

字段：
- `store_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `source`：`TEXT` (PK/FK)
- `epoch`：`INTEGER`
- `command_revision`：`INTEGER`
- `generation`：`INTEGER`
- `revision`：`INTEGER`
- `requested_from`：`INTEGER`
- `requested_to`：`INTEGER`
- `covered_from`：`INTEGER`
- `since`：`INTEGER`
- `to`：`INTEGER`
- `cursor`：`TEXT`
- `recent_cursors`：`TEXT`
- `state`：`TEXT`
- `due_at`：`INTEGER`
- `pages_read`：`INTEGER`
- `last_lane`：`TEXT`

外键：
- `store_id` → `store_sync_source.store_id`，删除时 `CASCADE`
- `organization_id` → `store_sync_source.organization_id`，删除时 `CASCADE`
- `source` → `store_sync_source.source`，删除时 `CASCADE`

```sql
CREATE TABLE "posting_history_sync" (
 store_id TEXT NOT NULL, organization_id TEXT NOT NULL, source TEXT NOT NULL,
 epoch INTEGER NOT NULL, command_revision INTEGER NOT NULL DEFAULT 1,generation INTEGER NOT NULL DEFAULT 1,revision INTEGER NOT NULL DEFAULT 0,
 requested_from INTEGER NOT NULL,requested_to INTEGER NOT NULL,covered_from INTEGER NOT NULL,since INTEGER NOT NULL,"to" INTEGER NOT NULL,
 cursor TEXT,recent_cursors TEXT NOT NULL DEFAULT '[]',state TEXT NOT NULL DEFAULT 'active',due_at INTEGER NOT NULL,pages_read INTEGER NOT NULL DEFAULT 0,last_lane TEXT NOT NULL DEFAULT 'details',
 PRIMARY KEY(store_id,source),FOREIGN KEY(store_id,organization_id,source) REFERENCES "store_sync_source"(store_id,organization_id,source) ON DELETE CASCADE,
 CONSTRAINT posting_history_source_valid CHECK(source IN ('fbs_postings','fbo_postings','fbp_postings')),
 CONSTRAINT posting_history_counters_valid CHECK(epoch>0 AND command_revision>0 AND generation>0 AND revision>=0 AND pages_read>=0),
 CONSTRAINT posting_history_requested_valid CHECK(requested_from>=946684800000 AND requested_from<requested_to AND covered_from BETWEEN requested_from AND requested_to),
 CONSTRAINT posting_history_bounds_valid CHECK(since>=requested_from AND "to">since AND "to"-since<=2678400000 AND "to"<=requested_to),
 CONSTRAINT posting_history_state_valid CHECK(state IN ('active','complete','cancelled') AND last_lane IN ('live','history','details')),
 CONSTRAINT posting_history_history_valid CHECK(json_valid(recent_cursors) AND json_type(recent_cursors)='array' AND json_array_length(recent_cursors)<=8)
)
```

### 29. `sync_bootstrap`

用途：首次启动全量同步标记。

字段：
- `id`：`TEXT` (PK)
- `started_at`：`INTEGER`
- `completed_at`：`INTEGER`
- `last_error`：`TEXT`

```sql
CREATE TABLE `sync_bootstrap` (
	`id` text PRIMARY KEY NOT NULL,
	`started_at` integer,
	`completed_at` integer,
	`last_error` text,
	CONSTRAINT "sync_bootstrap_time_valid" CHECK(
		("started_at" IS NULL OR typeof("started_at")='integer' AND "started_at" BETWEEN 0 AND 8640000000000000)
		AND ("completed_at" IS NULL OR typeof("completed_at")='integer' AND "completed_at" BETWEEN 0 AND 8640000000000000))
)
```

### 30. `ozon_push_event`

用途：Ozon Push 事件及处理状态。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `generation`：`INTEGER`
- `dedupe_key`：`TEXT`
- `notification_type`：`TEXT`
- `source`：`TEXT`
- `hint`：`TEXT`
- `simulated`：`INTEGER`
- `requires_review`：`INTEGER`
- `state`：`TEXT`
- `attempts`：`INTEGER`
- `next_attempt_at`：`INTEGER`
- `lease_token`：`TEXT`
- `lease_until`：`INTEGER`
- `progress`：`TEXT`
- `received_at`：`INTEGER`
- `finished_at`：`INTEGER`
- `last_error`：`TEXT`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE ozon_push_event (
 id TEXT PRIMARY KEY NOT NULL,organization_id TEXT NOT NULL,store_id TEXT NOT NULL,generation INTEGER NOT NULL,
 dedupe_key TEXT NOT NULL,notification_type TEXT NOT NULL,source TEXT NOT NULL,
 hint TEXT NOT NULL CHECK(json_valid(hint) AND json_type(hint)='object'),
 simulated INTEGER NOT NULL DEFAULT 0 CHECK(simulated IN (0,1)),requires_review INTEGER NOT NULL DEFAULT 0 CHECK(requires_review IN (0,1)),
 state TEXT NOT NULL CHECK(state IN ('pending','processing','retry','completed','ignored','failed')),
 attempts INTEGER NOT NULL DEFAULT 0 CHECK(attempts>=0),next_attempt_at INTEGER NOT NULL,
 lease_token TEXT,lease_until INTEGER,progress TEXT NOT NULL DEFAULT '{}' CHECK(json_valid(progress)),
 received_at INTEGER NOT NULL,finished_at INTEGER,last_error TEXT,
 FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE,
 UNIQUE(store_id,generation,dedupe_key)
)
```

### 31. `ozon_push_live_message`

用途：Push 事件与实时消息的关联。

字段：
- `message_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `conversation_id`：`TEXT` (FK)
- `push_event_id`：`TEXT` (FK)
- `observed_at`：`INTEGER`

外键：
- `push_event_id` → `ozon_push_event.id`，删除时 `CASCADE`
- `message_id` → `message.id`，删除时 `CASCADE`
- `organization_id` → `message.organization_id`，删除时 `CASCADE`
- `store_id` → `message.store_id`，删除时 `CASCADE`
- `conversation_id` → `message.conversation_id`，删除时 `CASCADE`

```sql
CREATE TABLE ozon_push_live_message (
 message_id TEXT PRIMARY KEY NOT NULL,organization_id TEXT NOT NULL,store_id TEXT NOT NULL,conversation_id TEXT NOT NULL,push_event_id TEXT NOT NULL,observed_at INTEGER NOT NULL,
 FOREIGN KEY(message_id,organization_id,store_id,conversation_id) REFERENCES message(id,organization_id,store_id,conversation_id) ON DELETE CASCADE,
 FOREIGN KEY(push_event_id) REFERENCES ozon_push_event(id) ON DELETE CASCADE
)
```

### 32. `ozon_push_chat_head`

用途：会话最新 Push 消息屏障。

字段：
- `conversation_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `message_id`：`TEXT` (FK)
- `push_event_id`：`TEXT` (FK)
- `observed_at`：`INTEGER`

外键：
- `push_event_id` → `ozon_push_event.id`，删除时 `CASCADE`
- `message_id` → `message.id`，删除时 `CASCADE`
- `organization_id` → `message.organization_id`，删除时 `CASCADE`
- `store_id` → `message.store_id`，删除时 `CASCADE`
- `conversation_id` → `message.conversation_id`，删除时 `CASCADE`
- `conversation_id` → `conversation.id`，删除时 `CASCADE`
- `organization_id` → `conversation.organization_id`，删除时 `CASCADE`
- `store_id` → `conversation.store_id`，删除时 `CASCADE`

```sql
CREATE TABLE ozon_push_chat_head (
 conversation_id TEXT PRIMARY KEY NOT NULL,organization_id TEXT NOT NULL,store_id TEXT NOT NULL,message_id TEXT,push_event_id TEXT,observed_at INTEGER NOT NULL,
 FOREIGN KEY(conversation_id,organization_id,store_id) REFERENCES conversation(id,organization_id,store_id) ON DELETE CASCADE,
 FOREIGN KEY(message_id,organization_id,store_id,conversation_id) REFERENCES message(id,organization_id,store_id,conversation_id) ON DELETE CASCADE,
 FOREIGN KEY(push_event_id) REFERENCES ozon_push_event(id) ON DELETE CASCADE
)
```

## 会话与消息

### 33. `conversation`

用途：平台聊天会话目录。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `channel_type`：`TEXT`
- `platform_thread_id`：`TEXT`
- `platform_type`：`TEXT`
- `platform_status`：`TEXT`
- `platform_created_at`：`INTEGER`
- `last_message_id`：`TEXT`
- `imported_at`：`INTEGER`
- `last_message_at`：`INTEGER`
- `message_sequence`：`INTEGER`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE `conversation` (
	`id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`channel_type` text DEFAULT 'private' NOT NULL,
	`platform_thread_id` text NOT NULL,
	`platform_type` text NOT NULL,
	`platform_status` text NOT NULL,
	`platform_created_at` integer NOT NULL,
	`last_message_id` text,
	`imported_at` integer NOT NULL,
	`last_message_at` integer, `message_sequence` integer DEFAULT 0 NOT NULL,
	FOREIGN KEY (`store_id`,`organization_id`) REFERENCES `store`(`id`,`organization_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "conversation_channel_valid" CHECK("conversation"."channel_type"='private')
)
```

### 34. `message`

用途：规范化聊天消息。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `conversation_id`：`TEXT` (FK)
- `platform_message_id`：`TEXT`
- `sender_id`：`TEXT`
- `sender_type`：`TEXT`
- `direction`：`TEXT`
- `content`：`TEXT`
- `is_image`：`INTEGER`
- `is_read`：`INTEGER`
- `order_number`：`TEXT`
- `sku`：`TEXT`
- `event_at`：`INTEGER`
- `received_at`：`INTEGER`
- `ingest_mode`：`TEXT`

外键：
- `conversation_id` → `conversation.id`，删除时 `CASCADE`
- `organization_id` → `conversation.organization_id`，删除时 `CASCADE`
- `store_id` → `conversation.store_id`，删除时 `CASCADE`

```sql
CREATE TABLE `message` (
	`id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`conversation_id` text NOT NULL,
	`platform_message_id` text NOT NULL,
	`sender_id` text,
	`sender_type` text NOT NULL,
	`direction` text NOT NULL,
	`content` text NOT NULL,
	`is_image` integer NOT NULL,
	`is_read` integer NOT NULL,
	`order_number` text,
	`sku` text,
	`event_at` integer NOT NULL,
	`received_at` integer NOT NULL,
	`ingest_mode` text NOT NULL,
	FOREIGN KEY (`conversation_id`,`organization_id`,`store_id`) REFERENCES `conversation`(`id`,`organization_id`,`store_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "message_content_json" CHECK(json_valid("message"."content") AND json_type("message"."content")='array'),
	CONSTRAINT "message_direction_valid" CHECK("message"."direction" IN ('inbound','outbound','unknown')),
	CONSTRAINT "message_mode_valid" CHECK("message"."ingest_mode" IN ('backfill','incremental'))
)
```

### 35. `message_append`

用途：消息追加顺序。

字段：
- `conversation_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `message_id`：`TEXT` (FK)
- `sequence`：`INTEGER` (PK)

外键：
- `message_id` → `message.id`，删除时 `CASCADE`
- `organization_id` → `message.organization_id`，删除时 `CASCADE`
- `store_id` → `message.store_id`，删除时 `CASCADE`
- `conversation_id` → `message.conversation_id`，删除时 `CASCADE`

```sql
CREATE TABLE `message_append` (
	`conversation_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`message_id` text NOT NULL,
	`sequence` integer NOT NULL,
	PRIMARY KEY(`conversation_id`, `sequence`),
	FOREIGN KEY (`message_id`,`organization_id`,`store_id`,`conversation_id`) REFERENCES `message`(`id`,`organization_id`,`store_id`,`conversation_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "message_append_sequence_valid" CHECK(typeof("message_append"."sequence")='integer' AND "message_append"."sequence" BETWEEN 1 AND 9007199254740991)
)
```

### 36. `ingest_event`

用途：入站事件、投递状态和 AI 入队边界。

字段：
- `id`：`TEXT` (PK)
- `schema_version`：`INTEGER`
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `conversation_id`：`TEXT` (FK)
- `message_id`：`TEXT` (FK)
- `state`：`TEXT`
- `live_observed_at`：`INTEGER`
- `trace_id`：`TEXT`
- `created_at`：`INTEGER`
- `delivery_due_at`：`INTEGER`
- `delivery_token`：`TEXT`
- `processed_at`：`INTEGER`
- `delivery_outcome`：`TEXT`

外键：
- `message_id` → `message.id`，删除时 `CASCADE`
- `organization_id` → `message.organization_id`，删除时 `CASCADE`
- `store_id` → `message.store_id`，删除时 `CASCADE`
- `conversation_id` → `message.conversation_id`，删除时 `CASCADE`

```sql
CREATE TABLE `ingest_event` (
	`id` text PRIMARY KEY NOT NULL,
	`schema_version` integer DEFAULT 1 NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`conversation_id` text NOT NULL,
	`message_id` text NOT NULL,
	`state` text NOT NULL,
	`live_observed_at` integer,
	`trace_id` text NOT NULL,
	`created_at` integer NOT NULL, `delivery_due_at` integer DEFAULT 0 NOT NULL, `delivery_token` text, `processed_at` integer, `delivery_outcome` text,
	FOREIGN KEY (`message_id`,`organization_id`,`store_id`,`conversation_id`) REFERENCES `message`(`id`,`organization_id`,`store_id`,`conversation_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "ingest_event_state_valid" CHECK("ingest_event"."state" IN ('pending','historical','observed')),
	CONSTRAINT "ingest_event_version_valid" CHECK("ingest_event"."schema_version"=1)
)
```

## 会话控制与回复

### 37. `conversation_control`

用途：会话当前控制状态投影。

字段：
- `conversation_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `controller_id`：`TEXT`
- `schema_version`：`INTEGER`
- `version`：`INTEGER`
- `control_epoch`：`INTEGER`
- `sequence`：`INTEGER`
- `lifecycle`：`TEXT`
- `reception`：`TEXT`
- `work_status`：`TEXT`
- `assigned_member_id`：`TEXT`
- `updated_at`：`INTEGER`
- `repair_due_at`：`INTEGER`

外键：
- `conversation_id` → `conversation.id`，删除时 `CASCADE`
- `organization_id` → `conversation.organization_id`，删除时 `CASCADE`
- `store_id` → `conversation.store_id`，删除时 `CASCADE`

```sql
CREATE TABLE `conversation_control` (
	`conversation_id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`controller_id` text NOT NULL,
	`schema_version` integer DEFAULT 1 NOT NULL,
	`version` integer DEFAULT 0 NOT NULL,
	`control_epoch` integer DEFAULT 0 NOT NULL,
	`sequence` integer DEFAULT 0 NOT NULL,
	`lifecycle` text DEFAULT 'open' NOT NULL,
	`reception` text DEFAULT 'paused' NOT NULL,
	`work_status` text,
	`assigned_member_id` text,
	`updated_at` integer DEFAULT 0 NOT NULL,
	`repair_due_at` integer NOT NULL,
	FOREIGN KEY (`conversation_id`,`organization_id`,`store_id`) REFERENCES `conversation`(`id`,`organization_id`,`store_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "conversation_control_schema_valid" CHECK("conversation_control"."schema_version" IN (1,2)),
	CONSTRAINT "conversation_control_work_status_valid" CHECK(("conversation_control"."schema_version"=1 AND "conversation_control"."work_status" IS NULL) OR ("conversation_control"."schema_version"=2 AND (("conversation_control"."lifecycle"='resolved' AND "conversation_control"."work_status" IS NULL) OR ("conversation_control"."lifecycle"='open' AND "conversation_control"."work_status" IS NOT NULL AND "conversation_control"."work_status" IN ('needs_reply','waiting_customer','waiting_internal'))))),
	CONSTRAINT "conversation_control_counters_valid" CHECK("conversation_control"."version" BETWEEN 0 AND 9007199254740991 AND "conversation_control"."control_epoch" BETWEEN 0 AND 9007199254740991 AND "conversation_control"."sequence" BETWEEN 0 AND 9007199254740991),
	CONSTRAINT "conversation_control_state_valid" CHECK("conversation_control"."lifecycle" IN ('open','resolved') AND "conversation_control"."reception" IN ('paused','human','ai') AND ("conversation_control"."reception"<>'ai' OR ("conversation_control"."schema_version"=2 AND "conversation_control"."lifecycle"='open' AND "conversation_control"."work_status"='needs_reply' AND "conversation_control"."assigned_member_id" IS NULL))),
	CONSTRAINT "conversation_control_time_valid" CHECK("conversation_control"."updated_at" BETWEEN 0 AND 8640000000000000 AND "conversation_control"."repair_due_at" BETWEEN 0 AND 8640000000000000)
)
```

### 38. `conversation_control_event`

用途：不可变会话控制事件流。

字段：
- `controller_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `conversation_id`：`TEXT` (FK)
- `sequence`：`INTEGER` (PK)
- `command_id`：`TEXT`
- `actor_user_id`：`TEXT`
- `actor_member_id`：`TEXT`
- `action`：`TEXT`
- `receipt`：`TEXT`
- `projected_at`：`INTEGER`

外键：
- `controller_id` → `conversation_control.controller_id`，删除时 `CASCADE`
- `organization_id` → `conversation_control.organization_id`，删除时 `CASCADE`
- `store_id` → `conversation_control.store_id`，删除时 `CASCADE`
- `conversation_id` → `conversation_control.conversation_id`，删除时 `CASCADE`

```sql
CREATE TABLE "conversation_control_event" (
	`controller_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`conversation_id` text NOT NULL,
	`sequence` integer NOT NULL,
	`command_id` text NOT NULL,
	`actor_user_id` text,
	`actor_member_id` text,
	`action` text NOT NULL,
	`receipt` text NOT NULL,
	`projected_at` integer NOT NULL,
	PRIMARY KEY(`controller_id`, `sequence`),
	FOREIGN KEY (`controller_id`,`organization_id`,`store_id`,`conversation_id`) REFERENCES `conversation_control`(`controller_id`,`organization_id`,`store_id`,`conversation_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "conversation_control_event_sequence_valid" CHECK("conversation_control_event"."sequence" BETWEEN 1 AND 9007199254740991),
	CONSTRAINT "conversation_control_event_action_valid" CHECK("conversation_control_event"."action" IN ('claim','takeover','resolve','reopen','set_work_status','transfer','add_note','send_reply','cancel_reply','ai_start','ai_resume','ai_listen','request_handoff','customer_message','ai_intake_start','ai_classification','ai_dispatch_stop','ai_send_reply')),
	CONSTRAINT "conversation_control_event_actor_valid" CHECK(("conversation_control_event"."action" IN ('ai_start','request_handoff','customer_message','ai_intake_start','ai_classification','ai_dispatch_stop','ai_send_reply') AND "conversation_control_event"."actor_user_id" IS NULL AND "conversation_control_event"."actor_member_id" IS NULL) OR ("conversation_control_event"."action" NOT IN ('ai_start','request_handoff','customer_message','ai_intake_start','ai_classification','ai_dispatch_stop','ai_send_reply') AND "conversation_control_event"."actor_user_id" IS NOT NULL AND "conversation_control_event"."actor_member_id" IS NOT NULL)),
	CONSTRAINT "conversation_control_event_receipt_valid" CHECK(json_valid("conversation_control_event"."receipt") AND json_type("conversation_control_event"."receipt")='object')
)
```

### 39. `handoff_follow_up_review`

用途：转人工后的跟进复核。

字段：
- `controller_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `conversation_id`：`TEXT` (FK)
- `run_id`：`TEXT` (PK)
- `source_sequence`：`INTEGER`
- `command_id`：`TEXT`
- `reviewer_user_id`：`TEXT`
- `reviewer_member_id`：`TEXT`
- `reviewer_name`：`TEXT`
- `reviewed_at`：`INTEGER`

外键：
- `controller_id` → `conversation_control.controller_id`，删除时 `CASCADE`
- `organization_id` → `conversation_control.organization_id`，删除时 `CASCADE`
- `store_id` → `conversation_control.store_id`，删除时 `CASCADE`
- `conversation_id` → `conversation_control.conversation_id`，删除时 `CASCADE`

```sql
CREATE TABLE `handoff_follow_up_review` (
	`controller_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`conversation_id` text NOT NULL,
	`run_id` text NOT NULL,
	`source_sequence` integer NOT NULL,
	`command_id` text NOT NULL,
	`reviewer_user_id` text NOT NULL,
	`reviewer_member_id` text NOT NULL,
	`reviewer_name` text NOT NULL,
	`reviewed_at` integer NOT NULL,
	PRIMARY KEY(`controller_id`, `run_id`),
	FOREIGN KEY (`controller_id`,`organization_id`,`store_id`,`conversation_id`) REFERENCES `conversation_control`(`controller_id`,`organization_id`,`store_id`,`conversation_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "handoff_follow_up_identity_valid" CHECK(length("handoff_follow_up_review"."run_id") BETWEEN 1 AND 256 AND length("handoff_follow_up_review"."command_id") BETWEEN 1 AND 256 AND length("handoff_follow_up_review"."reviewer_user_id") BETWEEN 1 AND 256 AND length("handoff_follow_up_review"."reviewer_member_id") BETWEEN 1 AND 256 AND length("handoff_follow_up_review"."reviewer_name")<=1000),
	CONSTRAINT "handoff_follow_up_sequence_valid" CHECK(typeof("handoff_follow_up_review"."source_sequence")='integer' AND "handoff_follow_up_review"."source_sequence" BETWEEN 1 AND 9007199254740991),
	CONSTRAINT "handoff_follow_up_time_valid" CHECK(typeof("handoff_follow_up_review"."reviewed_at")='integer' AND "handoff_follow_up_review"."reviewed_at" BETWEEN 0 AND 8640000000000000)
)
```

### 40. `handoff_follow_up_item_event`

用途：跟进项证据事件。

字段：
- `controller_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `conversation_id`：`TEXT` (FK)
- `run_id`：`TEXT` (PK)
- `source_sequence`：`INTEGER`
- `item_index`：`INTEGER` (PK)
- `revision`：`INTEGER` (PK)
- `command_id`：`TEXT`
- `actor_user_id`：`TEXT`
- `actor_member_id`：`TEXT`
- `actor_name`：`TEXT`
- `status`：`TEXT`
- `evidence_message_id`：`TEXT` (FK)
- `created_at`：`INTEGER`

外键：
- `evidence_message_id` → `message.id`，删除时 `CASCADE`
- `organization_id` → `message.organization_id`，删除时 `CASCADE`
- `store_id` → `message.store_id`，删除时 `CASCADE`
- `conversation_id` → `message.conversation_id`，删除时 `CASCADE`
- `controller_id` → `conversation_control.controller_id`，删除时 `CASCADE`
- `organization_id` → `conversation_control.organization_id`，删除时 `CASCADE`
- `store_id` → `conversation_control.store_id`，删除时 `CASCADE`
- `conversation_id` → `conversation_control.conversation_id`，删除时 `CASCADE`

```sql
CREATE TABLE `handoff_follow_up_item_event` (
	`controller_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`conversation_id` text NOT NULL,
	`run_id` text NOT NULL,
	`source_sequence` integer NOT NULL,
	`item_index` integer NOT NULL,
	`revision` integer NOT NULL,
	`command_id` text NOT NULL,
	`actor_user_id` text NOT NULL,
	`actor_member_id` text NOT NULL,
	`actor_name` text NOT NULL,
	`status` text NOT NULL,
	`evidence_message_id` text,
	`created_at` integer NOT NULL,
	PRIMARY KEY(`controller_id`, `run_id`, `item_index`, `revision`),
	FOREIGN KEY (`controller_id`,`organization_id`,`store_id`,`conversation_id`) REFERENCES `conversation_control`(`controller_id`,`organization_id`,`store_id`,`conversation_id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`evidence_message_id`,`organization_id`,`store_id`,`conversation_id`) REFERENCES `message`(`id`,`organization_id`,`store_id`,`conversation_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "handoff_follow_up_item_identity_valid" CHECK(length("handoff_follow_up_item_event"."run_id") BETWEEN 1 AND 256 AND length("handoff_follow_up_item_event"."command_id") BETWEEN 1 AND 256 AND length("handoff_follow_up_item_event"."actor_user_id") BETWEEN 1 AND 256 AND length("handoff_follow_up_item_event"."actor_member_id") BETWEEN 1 AND 256 AND length("handoff_follow_up_item_event"."actor_name")<=1000),
	CONSTRAINT "handoff_follow_up_item_position_valid" CHECK(typeof("handoff_follow_up_item_event"."source_sequence")='integer' AND "handoff_follow_up_item_event"."source_sequence" BETWEEN 1 AND 9007199254740991 AND typeof("handoff_follow_up_item_event"."item_index")='integer' AND "handoff_follow_up_item_event"."item_index" BETWEEN 0 AND 7 AND typeof("handoff_follow_up_item_event"."revision")='integer' AND "handoff_follow_up_item_event"."revision" BETWEEN 1 AND 9007199254740991),
	CONSTRAINT "handoff_follow_up_item_status_valid" CHECK(("handoff_follow_up_item_event"."status"='evidence_linked' AND "handoff_follow_up_item_event"."evidence_message_id" IS NOT NULL) OR ("handoff_follow_up_item_event"."status" IN ('pending','not_required','unavailable') AND "handoff_follow_up_item_event"."evidence_message_id" IS NULL)),
	CONSTRAINT "handoff_follow_up_item_time_valid" CHECK(typeof("handoff_follow_up_item_event"."created_at")='integer' AND "handoff_follow_up_item_event"."created_at" BETWEEN 0 AND 8640000000000000)
)
```

### 41. `send_intent`

用途：人工或 AI 回复意图。

字段：
- `controller_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `conversation_id`：`TEXT` (FK)
- `id`：`TEXT` (PK)
- `schema_version`：`INTEGER`
- `command_id`：`TEXT`
- `actor_user_id`：`TEXT`
- `actor_member_id`：`TEXT`
- `ai_run_id`：`TEXT` (FK)
- `body`：`TEXT`
- `body_hash`：`TEXT`
- `platform_thread_id`：`TEXT`
- `credential_version`：`INTEGER`
- `control_epoch`：`INTEGER`
- `state`：`TEXT`
- `revision`：`INTEGER`
- `created_at`：`INTEGER`
- `updated_at`：`INTEGER`
- `due_at`：`INTEGER`
- `last_error`：`TEXT`
- `projected_at`：`INTEGER`

外键：
- `controller_id` → `conversation_control.controller_id`，删除时 `CASCADE`
- `organization_id` → `conversation_control.organization_id`，删除时 `CASCADE`
- `store_id` → `conversation_control.store_id`，删除时 `CASCADE`
- `conversation_id` → `conversation_control.conversation_id`，删除时 `CASCADE`
- `ai_run_id` → `ai_execution.id`，删除时 `RESTRICT`

```sql
CREATE TABLE "send_intent" (
	`controller_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`conversation_id` text NOT NULL,
	`id` text NOT NULL,
	`schema_version` integer NOT NULL,
	`command_id` text NOT NULL,
	`actor_user_id` text,
	`actor_member_id` text,
	`ai_run_id` text,
	`body` text NOT NULL,
	`body_hash` text NOT NULL,
	`platform_thread_id` text NOT NULL,
	`credential_version` integer NOT NULL,
	`control_epoch` integer NOT NULL,
	`state` text NOT NULL,
	`revision` integer NOT NULL,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	`due_at` integer,
	`last_error` text,
	`projected_at` integer NOT NULL,
	PRIMARY KEY(`controller_id`, `id`),
	FOREIGN KEY (`ai_run_id`) REFERENCES `ai_execution`(`id`) ON UPDATE no action ON DELETE restrict,
	FOREIGN KEY (`controller_id`,`organization_id`,`store_id`,`conversation_id`) REFERENCES `conversation_control`(`controller_id`,`organization_id`,`store_id`,`conversation_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "send_intent_version_valid" CHECK("send_intent"."schema_version" IN (1,2) AND "send_intent"."id"="send_intent"."command_id" AND "send_intent"."revision" BETWEEN 1 AND 9007199254740991 AND "send_intent"."credential_version" BETWEEN 1 AND 9007199254740991 AND "send_intent"."control_epoch" BETWEEN 0 AND 9007199254740991),
	CONSTRAINT "send_intent_actor_valid" CHECK(("send_intent"."schema_version"=1 AND "send_intent"."actor_user_id" IS NOT NULL AND "send_intent"."actor_member_id" IS NOT NULL AND "send_intent"."ai_run_id" IS NULL) OR ("send_intent"."schema_version"=2 AND "send_intent"."actor_user_id" IS NULL AND "send_intent"."actor_member_id" IS NULL AND "send_intent"."ai_run_id" IS NOT NULL AND "send_intent"."id"='ai-reply:'||"send_intent"."ai_run_id")),
	CONSTRAINT "send_intent_state_valid" CHECK("send_intent"."state" IN ('queued','sending','sent','failed','unknown','skipped','canceled') AND ("send_intent"."state"<>'canceled' OR ("send_intent"."due_at" IS NULL AND "send_intent"."last_error" IS NULL))),
	CONSTRAINT "send_intent_time_valid" CHECK("send_intent"."created_at" BETWEEN 0 AND 8640000000000000 AND "send_intent"."updated_at" BETWEEN "send_intent"."created_at" AND 8640000000000000 AND ("send_intent"."due_at" IS NULL OR "send_intent"."due_at" BETWEEN 0 AND 8640000000000000) AND "send_intent"."projected_at" BETWEEN 0 AND 8640000000000000)
)
```

### 42. `send_attempt`

用途：平台发送尝试与结果。

字段：
- `controller_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `conversation_id`：`TEXT` (FK)
- `id`：`TEXT` (PK)
- `intent_id`：`TEXT` (FK)
- `revision`：`INTEGER`
- `state`：`TEXT`
- `started_at`：`INTEGER`
- `deadline_at`：`INTEGER`
- `finished_at`：`INTEGER`
- `http_status`：`INTEGER`
- `provider_result`：`TEXT`
- `error_code`：`TEXT`
- `projected_at`：`INTEGER`

外键：
- `controller_id` → `send_intent.controller_id`，删除时 `CASCADE`
- `intent_id` → `send_intent.id`，删除时 `CASCADE`
- `organization_id` → `send_intent.organization_id`，删除时 `CASCADE`
- `store_id` → `send_intent.store_id`，删除时 `CASCADE`
- `conversation_id` → `send_intent.conversation_id`，删除时 `CASCADE`

```sql
CREATE TABLE `send_attempt` (
	`controller_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`conversation_id` text NOT NULL,
	`id` text NOT NULL,
	`intent_id` text NOT NULL,
	`revision` integer NOT NULL,
	`state` text NOT NULL,
	`started_at` integer NOT NULL,
	`deadline_at` integer NOT NULL,
	`finished_at` integer,
	`http_status` integer,
	`provider_result` text,
	`error_code` text,
	`projected_at` integer NOT NULL,
	PRIMARY KEY(`controller_id`, `id`),
	FOREIGN KEY (`controller_id`,`intent_id`,`organization_id`,`store_id`,`conversation_id`) REFERENCES `send_intent`(`controller_id`,`id`,`organization_id`,`store_id`,`conversation_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "send_attempt_identity_valid" CHECK("send_attempt"."id"="send_attempt"."intent_id"||':1' AND "send_attempt"."revision" BETWEEN 1 AND 9007199254740991),
	CONSTRAINT "send_attempt_state_valid" CHECK("send_attempt"."state" IN ('sending','sent','failed','unknown') AND ("send_attempt"."provider_result" IS NULL OR "send_attempt"."provider_result"='success')),
	CONSTRAINT "send_attempt_time_valid" CHECK("send_attempt"."started_at" BETWEEN 0 AND 8640000000000000 AND "send_attempt"."deadline_at" BETWEEN "send_attempt"."started_at" AND 8640000000000000 AND ("send_attempt"."finished_at" IS NULL OR "send_attempt"."finished_at" BETWEEN "send_attempt"."started_at" AND 8640000000000000) AND ("send_attempt"."http_status" IS NULL OR "send_attempt"."http_status" BETWEEN 100 AND 599) AND "send_attempt"."projected_at" BETWEEN 0 AND 8640000000000000)
)
```

## AI 运行与证据

### 43. `ai_execution`

用途：AI 运行的冻结输入、配置、回执和关闭证据。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `conversation_id`：`TEXT` (FK)
- `controller_id`：`TEXT`
- `payload`：`TEXT`
- `payload_hash`：`TEXT`
- `config`：`TEXT`
- `per_generation_micros`：`INTEGER`
- `reserved_micros`：`INTEGER`
- `max_generations`：`INTEGER`
- `generations`：`INTEGER`
- `created_at`：`INTEGER`
- `receipt`：`TEXT`
- `closure`：`TEXT`
- `commit_token`：`TEXT`
- `repair_due_at`：`INTEGER`
- `repair_token`：`TEXT`
- `reply`：`TEXT`

外键：
- `conversation_id` → `conversation.id`，删除时 `RESTRICT`
- `organization_id` → `conversation.organization_id`，删除时 `RESTRICT`
- `store_id` → `conversation.store_id`，删除时 `RESTRICT`

```sql
CREATE TABLE "ai_execution" (
 id text PRIMARY KEY NOT NULL,
 organization_id text NOT NULL,
 store_id text NOT NULL,
 conversation_id text NOT NULL,
 controller_id text NOT NULL,
 payload text NOT NULL,
 payload_hash text NOT NULL,
 config text NOT NULL,
 per_generation_micros integer NOT NULL,
 reserved_micros integer NOT NULL,
 max_generations integer NOT NULL,
 generations integer DEFAULT 0 NOT NULL,
 created_at integer NOT NULL,
 receipt text,
 closure text,
 commit_token text,
 repair_due_at integer DEFAULT 0,
 repair_token text,
 reply text,
 FOREIGN KEY(conversation_id,organization_id,store_id) REFERENCES conversation(id,organization_id,store_id) ON UPDATE no action ON DELETE restrict,
 CONSTRAINT ai_execution_payload_valid CHECK(json_valid(payload) AND json_type(payload)='object' AND length(CAST(payload AS BLOB)) BETWEEN 1 AND 98304
  AND length(payload_hash)=64 AND payload_hash NOT GLOB '*[^0-9a-f]*' AND json_valid(config) AND json_type(config)='object'),
 CONSTRAINT ai_execution_amounts_valid CHECK(typeof(per_generation_micros)='integer' AND per_generation_micros BETWEEN 0 AND 9007199254740991
  AND typeof(reserved_micros)='integer' AND reserved_micros BETWEEN 0 AND 9007199254740991 AND reserved_micros=per_generation_micros*max_generations),
 CONSTRAINT ai_execution_generations_valid CHECK(typeof(max_generations)='integer' AND max_generations BETWEEN 1 AND 8 AND typeof(generations)='integer' AND generations BETWEEN 0 AND max_generations),
 CONSTRAINT ai_execution_records_valid CHECK((receipt IS NULL OR (json_valid(receipt) AND json_type(receipt)='object')) AND (closure IS NULL OR (json_valid(closure) AND json_type(closure)='object')) AND (reply IS NULL OR (json_valid(reply) AND json_type(reply)='object'))),
 CONSTRAINT ai_execution_time_valid CHECK(typeof(created_at)='integer' AND created_at BETWEEN 0 AND 8640000000000000)
)
```

### 44. `ai_generation`

用途：每次模型调用的 token 用量与估算成本。

字段：
- `run_id`：`TEXT` (PK/FK)
- `sequence`：`INTEGER` (PK)
- `claimed_at`：`INTEGER`
- `usage`：`TEXT`
- `charged_micros`：`INTEGER`
- `settled_at`：`INTEGER`

外键：
- `run_id` → `ai_execution.id`，删除时 `RESTRICT`

```sql
CREATE TABLE `ai_generation` (
	`run_id` text NOT NULL,
	`sequence` integer NOT NULL,
	`claimed_at` integer NOT NULL,
	`usage` text,
	`charged_micros` integer,
	`settled_at` integer,
	PRIMARY KEY(`run_id`, `sequence`),
	FOREIGN KEY (`run_id`) REFERENCES `ai_execution`(`id`) ON UPDATE no action ON DELETE restrict,
	CONSTRAINT "ai_generation_sequence_valid" CHECK(typeof("ai_generation"."sequence")='integer' AND "ai_generation"."sequence" BETWEEN 1 AND 8),
	CONSTRAINT "ai_generation_time_valid" CHECK(typeof("ai_generation"."claimed_at")='integer' AND "ai_generation"."claimed_at" BETWEEN 0 AND 8640000000000000 AND ("ai_generation"."settled_at" IS NULL OR (typeof("ai_generation"."settled_at")='integer' AND "ai_generation"."settled_at" BETWEEN "ai_generation"."claimed_at" AND 8640000000000000))),
	CONSTRAINT "ai_generation_settlement_valid" CHECK(("ai_generation"."usage" IS NULL AND "ai_generation"."charged_micros" IS NULL AND "ai_generation"."settled_at" IS NULL) OR
  ("ai_generation"."usage" IS NOT NULL AND json_valid("ai_generation"."usage") AND json_type("ai_generation"."usage")='object' AND "ai_generation"."charged_micros" IS NOT NULL AND typeof("ai_generation"."charged_micros")='integer' AND "ai_generation"."charged_micros" BETWEEN 0 AND 9007199254740991 AND "ai_generation"."settled_at" IS NOT NULL))
)
```

### 45. `ai_dispatch`

用途：AI 派发任务。

字段：
- `controller_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `conversation_id`：`TEXT` (FK)
- `event_id`：`TEXT` (FK)
- `input_sequence`：`INTEGER`
- `run_id`：`TEXT`
- `created_at`：`INTEGER`
- `due_at`：`INTEGER`
- `token`：`TEXT`

外键：
- `event_id` → `ingest_event.id`，删除时 `CASCADE`
- `controller_id` → `conversation_control.controller_id`，删除时 `CASCADE`
- `organization_id` → `conversation_control.organization_id`，删除时 `CASCADE`
- `store_id` → `conversation_control.store_id`，删除时 `CASCADE`
- `conversation_id` → `conversation_control.conversation_id`，删除时 `CASCADE`

```sql
CREATE TABLE `ai_dispatch` (
	`controller_id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`conversation_id` text NOT NULL,
	`event_id` text NOT NULL,
	`input_sequence` integer NOT NULL,
	`run_id` text NOT NULL,
	`created_at` integer NOT NULL,
	`due_at` integer,
	`token` text,
	FOREIGN KEY (`controller_id`,`organization_id`,`store_id`,`conversation_id`) REFERENCES `conversation_control`(`controller_id`,`organization_id`,`store_id`,`conversation_id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`event_id`) REFERENCES `ingest_event`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "ai_dispatch_sequence_valid" CHECK("ai_dispatch"."input_sequence" BETWEEN 1 AND 9007199254740991),
	CONSTRAINT "ai_dispatch_time_valid" CHECK("ai_dispatch"."created_at" BETWEEN 0 AND 8640000000000000 AND ("ai_dispatch"."due_at" IS NULL OR "ai_dispatch"."due_at" BETWEEN 0 AND 8640000000000000))
)
```

### 46. `ai_loop_snapshot`

用途：Agent 循环展示快照。

字段：
- `run_id`：`TEXT` (PK)
- `organization_id`：`TEXT`
- `store_id`：`TEXT`
- `conversation_id`：`TEXT`
- `payload`：`TEXT`
- `created_at`：`INTEGER`

```sql
CREATE TABLE `ai_loop_snapshot` (
	`run_id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`conversation_id` text NOT NULL,
	`payload` text NOT NULL,
	`created_at` integer NOT NULL,
	CONSTRAINT "ai_loop_snapshot_payload_valid" CHECK(json_valid(`payload`) AND json_type(`payload`)='object' AND length(CAST(`payload` AS BLOB)) BETWEEN 2 AND 65536)
)
```

### 47. `ai_document_evidence`

用途：AI 运行冻结的文档证据。

字段：
- `run_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT`
- `scope`：`TEXT`
- `profile`：`TEXT`
- `question_hash`：`TEXT`
- `documents`：`TEXT`
- `created_at`：`INTEGER`
- `updated_at`：`INTEGER`

外键：
- `run_id` → `ai_execution.id`，删除时 `RESTRICT`

```sql
CREATE TABLE `ai_document_evidence` (
	`run_id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`scope` text NOT NULL,
	`profile` text NOT NULL,
	`question_hash` text NOT NULL,
	`documents` text NOT NULL,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`run_id`) REFERENCES `ai_execution`(`id`) ON UPDATE no action ON DELETE restrict,
	CONSTRAINT "ai_document_evidence_valid" CHECK(json_valid("scope") AND json_type("scope")='object'
  AND json_valid("documents") AND json_type("documents")='array' AND json_array_length("documents") BETWEEN 1 AND 10
  AND length("profile") BETWEEN 1 AND 64
  AND length("question_hash")=64 AND "question_hash" NOT GLOB '*[^0-9a-f]*'
  AND typeof("created_at")='integer' AND "created_at" BETWEEN 0 AND 8640000000000000
  AND typeof("updated_at")='integer' AND "updated_at" BETWEEN 0 AND 8640000000000000)
)
```

### 48. `ai_fact_evidence`

用途：AI 运行冻结的商品/订单事实证据。

字段：
- `id`：`TEXT` (PK)
- `run_id`：`TEXT` (FK)
- `organization_id`：`TEXT`
- `store_id`：`TEXT`
- `conversation_id`：`TEXT`
- `kind`：`TEXT`
- `ref`：`TEXT`
- `snapshot_hash`：`TEXT`
- `snapshot`：`TEXT`
- `observed_at`：`INTEGER`
- `created_at`：`INTEGER`

外键：
- `run_id` → `ai_execution.id`，删除时 `RESTRICT`

```sql
CREATE TABLE `ai_fact_evidence` (
	`id` text PRIMARY KEY NOT NULL,
	`run_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`conversation_id` text NOT NULL,
	`kind` text NOT NULL,
	`ref` text NOT NULL,
	`snapshot_hash` text NOT NULL,
	`snapshot` text NOT NULL,
	`observed_at` integer NOT NULL,
	`created_at` integer NOT NULL,
	FOREIGN KEY (`run_id`) REFERENCES `ai_execution`(`id`) ON UPDATE no action ON DELETE restrict,
	CONSTRAINT "ai_fact_evidence_scope_valid" CHECK(length("organization_id") BETWEEN 1 AND 256 AND length("store_id") BETWEEN 1 AND 256 AND length("conversation_id") BETWEEN 1 AND 256),
	CONSTRAINT "ai_fact_evidence_kind_valid" CHECK("kind" IN ('product','order')),
	CONSTRAINT "ai_fact_evidence_ref_valid" CHECK(length("ref") BETWEEN 1 AND 256),
	CONSTRAINT "ai_fact_evidence_hash_valid" CHECK(length("snapshot_hash")=64 AND "snapshot_hash" NOT GLOB '*[^0-9a-f]*'),
	CONSTRAINT "ai_fact_evidence_snapshot_valid" CHECK(json_valid("snapshot") AND json_type("snapshot")='object'),
	CONSTRAINT "ai_fact_evidence_time_valid" CHECK(typeof("observed_at")='integer' AND "observed_at" BETWEEN 0 AND 8640000000000000 AND typeof("created_at")='integer' AND "created_at" BETWEEN 0 AND 8640000000000000)
)
```

## 知识库

### 49. `knowledge_document`

用途：知识文档及当前发布指针。

字段：
- `organization_id`：`TEXT` (PK/FK)
- `id`：`TEXT` (PK)
- `kind`：`TEXT`
- `store_id`：`TEXT` (FK)
- `product_ref`：`TEXT`
- `language`：`TEXT`
- `version`：`INTEGER`
- `draft_revision`：`INTEGER`
- `active_revision`：`INTEGER`
- `mutation_id`：`TEXT`
- `updated_at`：`INTEGER`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE `knowledge_document` (
	`organization_id` text NOT NULL,
	`id` text NOT NULL,
	`kind` text NOT NULL,
	`store_id` text,
	`product_ref` text,
	`language` text NOT NULL,
	`version` integer NOT NULL,
	`draft_revision` integer NOT NULL,
	`active_revision` integer,
	`mutation_id` text NOT NULL,
	`updated_at` integer NOT NULL,
	PRIMARY KEY(`organization_id`, `id`),
	FOREIGN KEY (`organization_id`) REFERENCES `organization`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`store_id`,`organization_id`) REFERENCES `store`(`id`,`organization_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "knowledge_document_scope" CHECK("knowledge_document"."kind" IN ('product','policy','guide','faq') AND "knowledge_document"."language" IN ('ru','zh-CN','en')
    AND ("knowledge_document"."product_ref" IS NULL OR "knowledge_document"."store_id" IS NOT NULL) AND ("knowledge_document"."kind"<>'product' OR "knowledge_document"."product_ref" IS NOT NULL)),
	CONSTRAINT "knowledge_document_version" CHECK("knowledge_document"."version" BETWEEN 1 AND 9007199254740991 AND "knowledge_document"."draft_revision" BETWEEN 1 AND "knowledge_document"."version"
    AND ("knowledge_document"."active_revision" IS NULL OR "knowledge_document"."active_revision" BETWEEN 1 AND "knowledge_document"."draft_revision"))
)
```

### 50. `knowledge_revision`

用途：不可变知识修订。

字段：
- `organization_id`：`TEXT` (PK/FK)
- `document_id`：`TEXT` (PK/FK)
- `revision`：`INTEGER` (PK)
- `title`：`TEXT`
- `source_json`：`TEXT`
- `content_hash`：`TEXT`
- `status`：`TEXT`
- `index_profile`：`TEXT`
- `mutation_id`：`TEXT`
- `tested_at`：`INTEGER`
- `created_at`：`INTEGER`
- `created_by`：`TEXT`
- `rollback_of`：`INTEGER`
- `published_profile`：`TEXT`
- `published_mutation_id`：`TEXT`
- `published_at`：`INTEGER`
- `markdown`：`TEXT`

外键：
- `organization_id` → `knowledge_document.organization_id`，删除时 `CASCADE`
- `document_id` → `knowledge_document.id`，删除时 `CASCADE`

```sql
CREATE TABLE `knowledge_revision` (
	`organization_id` text NOT NULL,
	`document_id` text NOT NULL,
	`revision` integer NOT NULL,
	`title` text NOT NULL,
	`source_json` text NOT NULL,
	`content_hash` text NOT NULL,
	`status` text NOT NULL,
	`index_profile` text,
	`mutation_id` text,
	`tested_at` integer,
	`created_at` integer NOT NULL,
	`created_by` text NOT NULL,
	`rollback_of` integer, `published_profile` text, `published_mutation_id` text, `published_at` integer, markdown text,
	PRIMARY KEY(`organization_id`, `document_id`, `revision`),
	FOREIGN KEY (`organization_id`,`document_id`) REFERENCES `knowledge_document`(`organization_id`,`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "knowledge_revision_valid" CHECK("knowledge_revision"."revision">0 AND json_valid("knowledge_revision"."source_json") AND length("knowledge_revision"."content_hash")=64
    AND "knowledge_revision"."status" IN ('draft','indexing','ready','failed') AND ("knowledge_revision"."tested_at" IS NULL OR "knowledge_revision"."status"='ready'))
)
```

### 51. `knowledge_chunk`

用途：知识分块。

字段：
- `organization_id`：`TEXT` (PK/FK)
- `document_id`：`TEXT` (FK)
- `revision`：`INTEGER` (FK)
- `id`：`TEXT` (PK)
- `ordinal`：`INTEGER`
- `body`：`TEXT`
- `body_hash`：`TEXT`

外键：
- `organization_id` → `knowledge_revision.organization_id`，删除时 `CASCADE`
- `document_id` → `knowledge_revision.document_id`，删除时 `CASCADE`
- `revision` → `knowledge_revision.revision`，删除时 `CASCADE`

```sql
CREATE TABLE `knowledge_chunk` (
	`organization_id` text NOT NULL,
	`document_id` text NOT NULL,
	`revision` integer NOT NULL,
	`id` text NOT NULL,
	`ordinal` integer NOT NULL,
	`body` text NOT NULL,
	`body_hash` text NOT NULL,
	PRIMARY KEY(`organization_id`, `id`),
	FOREIGN KEY (`organization_id`,`document_id`,`revision`) REFERENCES `knowledge_revision`(`organization_id`,`document_id`,`revision`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "knowledge_chunk_valid" CHECK("knowledge_chunk"."ordinal">=0 AND length("knowledge_chunk"."id")=64 AND length("knowledge_chunk"."body_hash")=64 AND length(CAST("knowledge_chunk"."body" AS BLOB)) BETWEEN 1 AND 2400)
)
```

### 52. `knowledge_product_source`

用途：商品快照到知识修订的来源关联。

字段：
- `organization_id`：`TEXT` (PK/FK)
- `document_id`：`TEXT` (PK/FK)
- `revision`：`INTEGER` (PK/FK)
- `store_id`：`TEXT` (FK)
- `product_id`：`TEXT` (FK)
- `snapshot_id`：`TEXT` (FK)

外键：
- `organization_id` → `product_source_snapshot.organization_id`，删除时 `CASCADE`
- `store_id` → `product_source_snapshot.store_id`，删除时 `CASCADE`
- `product_id` → `product_source_snapshot.product_id`，删除时 `CASCADE`
- `snapshot_id` → `product_source_snapshot.id`，删除时 `CASCADE`
- `organization_id` → `knowledge_revision.organization_id`，删除时 `CASCADE`
- `document_id` → `knowledge_revision.document_id`，删除时 `CASCADE`
- `revision` → `knowledge_revision.revision`，删除时 `CASCADE`

```sql
CREATE TABLE `knowledge_product_source` (
	`organization_id` text NOT NULL,
	`document_id` text NOT NULL,
	`revision` integer NOT NULL,
	`store_id` text NOT NULL,
	`product_id` text NOT NULL,
	`snapshot_id` text NOT NULL,
	PRIMARY KEY(`organization_id`, `document_id`, `revision`),
	FOREIGN KEY (`organization_id`,`document_id`,`revision`) REFERENCES `knowledge_revision`(`organization_id`,`document_id`,`revision`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`organization_id`,`store_id`,`product_id`,`snapshot_id`) REFERENCES `product_source_snapshot`(`organization_id`,`store_id`,`product_id`,`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "knowledge_product_source_revision" CHECK("knowledge_product_source"."revision">0)
)
```

### 53. `knowledge_audit_event`

用途：知识操作审计。

字段：
- `id`：`TEXT` (PK)
- `request_id`：`TEXT`
- `organization_id`：`TEXT`
- `document_id`：`TEXT`
- `actor_user_id`：`TEXT`
- `action`：`TEXT`
- `outcome`：`TEXT`
- `expected_version`：`INTEGER`
- `created_at`：`INTEGER`

```sql
CREATE TABLE `knowledge_audit_event` (
	`id` text PRIMARY KEY NOT NULL,
	`request_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`document_id` text NOT NULL,
	`actor_user_id` text NOT NULL,
	`action` text NOT NULL,
	`outcome` text NOT NULL,
	`expected_version` integer NOT NULL,
	`created_at` integer NOT NULL
)
```

### 54. `knowledge_text_search`

用途：FTS5 trigram 派生搜索索引。

字段：
- `organization_id`：`TEXT`
- `document_id`：`TEXT`
- `revision`：`TEXT`
- `chunk_id`：`TEXT`
- `title`：`TEXT`
- `body`：`TEXT`

```sql
CREATE VIRTUAL TABLE knowledge_text_search USING fts5(
  organization_id UNINDEXED,
  document_id UNINDEXED,
  revision UNINDEXED,
  chunk_id UNINDEXED,
  title,
  body,
  tokenize='trigram'
)
```

## 商品

### 55. `product`

用途：商店同步的商品当前投影。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (PK/FK)
- `listing`：`TEXT`
- `list_observed_at`：`INTEGER`
- `facts`：`TEXT`
- `facts_observed_at`：`INTEGER`
- `detail_epoch`：`INTEGER`
- `detail_generation`：`INTEGER`
- `detail_revision`：`INTEGER`
- `detail_state`：`TEXT`
- `detail_attempt`：`INTEGER`
- `detail_due_at`：`INTEGER`
- `detail_error`：`TEXT`
- `model_id`：`TEXT`
- `stock_has_stock`：`INTEGER`
- `stock_observed_at`：`INTEGER`
- `offer_id`：`TEXT`
- `sku`：`TEXT`
- `name`：`TEXT`
- `price`：`TEXT`
- `currency`：`TEXT`
- `archived`：`INTEGER`
- `listed_at`：`INTEGER`
- `primary_image`：`TEXT`
- `has_fbo_stocks`：`INTEGER`
- `has_fbs_stocks`：`INTEGER`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE "product" (
 id text NOT NULL,
 organization_id text NOT NULL,
 store_id text NOT NULL,
 listing text NOT NULL,
 list_observed_at integer NOT NULL,
 facts text,
 facts_observed_at integer,
 detail_epoch integer NOT NULL,
 detail_generation integer NOT NULL,
 detail_revision integer NOT NULL DEFAULT 0,
 detail_state text NOT NULL DEFAULT 'pending',
 detail_attempt integer NOT NULL DEFAULT 0,
 detail_due_at integer NOT NULL,
 detail_error text,
 model_id text,
 stock_has_stock INTEGER CONSTRAINT product_stock_has_stock_valid CHECK(stock_has_stock IS NULL OR stock_has_stock IN (0,1)),
 stock_observed_at INTEGER, offer_id TEXT, sku TEXT, name TEXT, price TEXT, currency TEXT, archived INTEGER, listed_at INTEGER, primary_image TEXT, has_fbo_stocks INTEGER, has_fbs_stocks INTEGER,
 PRIMARY KEY(store_id,id),
 FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON UPDATE no action ON DELETE cascade,
 CONSTRAINT product_listing_json CHECK(json_valid(listing) AND json_type(listing)='object'),
 CONSTRAINT product_facts_json CHECK(facts IS NULL OR (json_valid(facts) AND json_type(facts)='object')),
 CONSTRAINT product_detail_state_valid CHECK(detail_state IN ('pending','complete','error')),
 CONSTRAINT product_detail_counters_valid CHECK(detail_epoch>0 AND detail_generation>0 AND detail_revision>=0 AND detail_attempt BETWEEN 0 AND 3)
)
```

### 56. `product_sync_state`

用途：商品详情同步状态、重试与到期时间。

字段：
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (PK/FK)
- `product_id`：`TEXT` (PK/FK)
- `epoch`：`INTEGER`
- `generation`：`INTEGER`
- `revision`：`INTEGER`
- `state`：`TEXT`
- `attempt`：`INTEGER`
- `due_at`：`INTEGER`
- `error`：`TEXT`

外键：
- `store_id` → `product.store_id`，删除时 `CASCADE`
- `organization_id` → `product.organization_id`，删除时 `CASCADE`
- `product_id` → `product.id`，删除时 `CASCADE`

```sql
CREATE TABLE product_sync_state (
 organization_id text NOT NULL,
 store_id text NOT NULL,
 product_id text NOT NULL,
 epoch integer NOT NULL,
 generation integer NOT NULL DEFAULT 1,
 revision integer NOT NULL DEFAULT 0,
 state text NOT NULL DEFAULT 'pending',
 attempt integer NOT NULL DEFAULT 0,
 due_at integer NOT NULL,
 error text,
 PRIMARY KEY(store_id,product_id),
 FOREIGN KEY(store_id,organization_id,product_id) REFERENCES product(store_id,organization_id,id) ON DELETE CASCADE,
 CONSTRAINT product_sync_state_state_valid CHECK(state IN ('pending','complete','error')),
 CONSTRAINT product_sync_state_counters_valid CHECK(epoch>0 AND generation>0 AND revision>=0 AND attempt BETWEEN 0 AND 3)
)
```

### 57. `product_source_snapshot`

用途：不可变商品详情快照。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `product_id`：`TEXT` (FK)
- `facts`：`TEXT`
- `observed_at`：`INTEGER`

外键：
- `store_id` → `product.store_id`，删除时 `CASCADE`
- `organization_id` → `product.organization_id`，删除时 `CASCADE`
- `product_id` → `product.id`，删除时 `CASCADE`

```sql
CREATE TABLE "product_source_snapshot" (
 id TEXT PRIMARY KEY NOT NULL,
 organization_id TEXT NOT NULL,
 store_id TEXT NOT NULL,
 product_id TEXT NOT NULL,
 facts TEXT NOT NULL,
 observed_at INTEGER NOT NULL,
 FOREIGN KEY(store_id,organization_id,product_id) REFERENCES product(store_id,organization_id,id) ON UPDATE no action ON DELETE cascade,
 CONSTRAINT product_snapshot_facts_json CHECK(json_valid(facts) AND json_type(facts)='object')
)
```

### 58. `product_alias`

用途：统一商品别名：SKU 与商家货号。

字段：
- `organization_id`：`TEXT` (PK/FK)
- `store_id`：`TEXT` (PK/FK)
- `kind`：`TEXT` (PK)
- `alias`：`TEXT` (PK)
- `product_id`：`TEXT` (PK/FK)
- `source`：`TEXT` (PK)

外键：
- `store_id` → `product.store_id`，删除时 `CASCADE`
- `organization_id` → `product.organization_id`，删除时 `CASCADE`
- `product_id` → `product.id`，删除时 `CASCADE`

```sql
CREATE TABLE product_alias (
 organization_id text NOT NULL,
 store_id text NOT NULL,
 kind text NOT NULL CHECK(kind IN ('sku','offer')),
 alias text NOT NULL,
 product_id text NOT NULL,
 source text NOT NULL CHECK(source IN ('list','details','merchant')),
 PRIMARY KEY(organization_id,store_id,kind,alias,product_id,source),
 FOREIGN KEY(store_id,organization_id,product_id) REFERENCES product(store_id,organization_id,id) ON DELETE CASCADE
)
```

### 59. `product_stock`

用途：分履约来源的库存观察值。

字段：
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (PK/FK)
- `product_id`：`TEXT` (PK/FK)
- `source`：`TEXT` (PK)
- `sku`：`TEXT` (PK)
- `present`：`INTEGER`
- `reserved`：`INTEGER`
- `observed_at`：`INTEGER`

外键：
- `store_id` → `product.store_id`，删除时 `CASCADE`
- `organization_id` → `product.organization_id`，删除时 `CASCADE`
- `product_id` → `product.id`，删除时 `CASCADE`

```sql
CREATE TABLE product_stock (
  organization_id TEXT NOT NULL,
  store_id TEXT NOT NULL,
  product_id TEXT NOT NULL,
  source TEXT NOT NULL,
  sku TEXT NOT NULL,
  present INTEGER NOT NULL,
  reserved INTEGER NOT NULL,
  observed_at INTEGER NOT NULL,
  PRIMARY KEY(store_id,product_id,source,sku),
  FOREIGN KEY(store_id,organization_id,product_id) REFERENCES product(store_id,organization_id,id) ON DELETE CASCADE,
  CONSTRAINT product_stock_quantity_valid CHECK(present>=0 AND reserved>=0),
  CONSTRAINT product_stock_source_valid CHECK(length(source) BETWEEN 1 AND 64),
  CONSTRAINT product_stock_sku_valid CHECK(length(sku) BETWEEN 1 AND 40 AND sku GLOB '[0-9]*')
)
```

### 60. `product_service_profile`

用途：客服用商品描述、属性和尺寸重量。

字段：
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (PK/FK)
- `product_id`：`TEXT` (PK/FK)
- `description`：`TEXT`
- `description_state`：`TEXT`
- `description_due_at`：`INTEGER`
- `description_attempt`：`INTEGER`
- `attributes_json`：`TEXT`
- `attributes_state`：`TEXT`
- `attributes_due_at`：`INTEGER`
- `attributes_attempt`：`INTEGER`
- `length_mm`：`INTEGER`
- `width_mm`：`INTEGER`
- `height_mm`：`INTEGER`
- `dimension_unit`：`TEXT`
- `weight_g`：`INTEGER`
- `weight_unit`：`TEXT`
- `observed_at`：`INTEGER`
- `updated_at`：`INTEGER`

外键：
- `store_id` → `product.store_id`，删除时 `CASCADE`
- `organization_id` → `product.organization_id`，删除时 `CASCADE`
- `product_id` → `product.id`，删除时 `CASCADE`

```sql
CREATE TABLE product_service_profile (
  organization_id TEXT NOT NULL,
  store_id TEXT NOT NULL,
  product_id TEXT NOT NULL,
  description TEXT,
  description_state TEXT NOT NULL DEFAULT 'pending' CHECK (description_state IN ('pending','complete','unavailable')),
  description_due_at INTEGER NOT NULL DEFAULT 0,
  description_attempt INTEGER NOT NULL DEFAULT 0 CHECK (description_attempt BETWEEN 0 AND 3),
  attributes_json TEXT,
  attributes_state TEXT NOT NULL DEFAULT 'pending' CHECK (attributes_state IN ('pending','complete','unavailable')),
  attributes_due_at INTEGER NOT NULL DEFAULT 0,
  attributes_attempt INTEGER NOT NULL DEFAULT 0 CHECK (attributes_attempt BETWEEN 0 AND 3),
  length_mm INTEGER,
  width_mm INTEGER,
  height_mm INTEGER,
  dimension_unit TEXT,
  weight_g INTEGER,
  weight_unit TEXT,
  observed_at INTEGER,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY (store_id, product_id),
  FOREIGN KEY (store_id, organization_id, product_id)
    REFERENCES product(store_id, organization_id, id) ON DELETE CASCADE,
  CHECK (description IS NULL OR length(description) <= 8000),
  CHECK (attributes_json IS NULL OR (json_valid(attributes_json) AND json_type(attributes_json) = 'array')),
  CHECK (length_mm IS NULL OR length_mm > 0),
  CHECK (width_mm IS NULL OR width_mm > 0),
  CHECK (height_mm IS NULL OR height_mm > 0),
  CHECK (weight_g IS NULL OR weight_g > 0),
  CHECK (dimension_unit IS NULL OR length(dimension_unit) BETWEEN 1 AND 8),
  CHECK (weight_unit IS NULL OR length(weight_unit) BETWEEN 1 AND 8)
)
```

### 61. `product_sourcing`

用途：商家维护的货源、采购页和参考采购价。

字段：
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (PK/FK)
- `product_id`：`TEXT` (PK/FK)
- `supply_source`：`TEXT`
- `purchase_price`：`TEXT`
- `purchase_currency`：`TEXT`
- `updated_at`：`INTEGER`
- `updated_by`：`TEXT`
- `purchase_url`：`TEXT`

外键：
- `store_id` → `product.store_id`，删除时 `CASCADE`
- `organization_id` → `product.organization_id`，删除时 `CASCADE`
- `product_id` → `product.id`，删除时 `CASCADE`

```sql
CREATE TABLE product_sourcing (
  organization_id text NOT NULL, store_id text NOT NULL, product_id text NOT NULL,
  supply_source text, purchase_price text, purchase_currency text,
  updated_at integer NOT NULL, updated_by text NOT NULL, purchase_url text CONSTRAINT product_sourcing_url_length CHECK(purchase_url IS NULL OR (length(purchase_url) BETWEEN 1 AND 2048)),
  PRIMARY KEY(store_id,product_id),
  FOREIGN KEY(store_id,organization_id,product_id) REFERENCES product(store_id,organization_id,id) ON DELETE CASCADE,
  CONSTRAINT product_sourcing_source_length CHECK(supply_source IS NULL OR (length(supply_source) BETWEEN 1 AND 200)),
  CONSTRAINT product_sourcing_price_format CHECK(purchase_price IS NULL OR (length(purchase_price)<=14 AND purchase_price GLOB '[0-9]*' AND purchase_currency IS NOT NULL)),
  CONSTRAINT product_sourcing_currency_format CHECK(purchase_currency IS NULL OR (length(purchase_currency)=3 AND purchase_currency=upper(purchase_currency) AND purchase_currency GLOB '[A-Z][A-Z][A-Z]')),
  CONSTRAINT product_sourcing_updated_valid CHECK(updated_at>=0 AND length(updated_by)>0)
)
```

### 62. `product_costing`

用途：按有效期划分的核算成本版本。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `product_id`：`TEXT` (FK)
- `purchase_price`：`TEXT`
- `purchase_currency`：`TEXT`
- `label_fee`：`TEXT`
- `list_price`：`TEXT`
- `promo_discount`：`TEXT`
- `ad_budget_rate`：`TEXT`
- `commission_rate`：`TEXT`
- `weight_grams`：`INTEGER`
- `supply_source`：`TEXT`
- `valid_from`：`INTEGER`
- `valid_to`：`INTEGER`
- `updated_at`：`INTEGER`
- `updated_by`：`TEXT`

外键：
- `store_id` → `product.store_id`，删除时 `CASCADE`
- `organization_id` → `product.organization_id`，删除时 `CASCADE`
- `product_id` → `product.id`，删除时 `CASCADE`

```sql
CREATE TABLE product_costing (
  id text NOT NULL, organization_id text NOT NULL, store_id text NOT NULL, product_id text NOT NULL,
  purchase_price text, purchase_currency text,
  label_fee text, list_price text,
  promo_discount text, ad_budget_rate text, commission_rate text,
  weight_grams integer, supply_source text,
  valid_from integer NOT NULL, valid_to integer,
  updated_at integer NOT NULL, updated_by text NOT NULL,
  PRIMARY KEY(id),
  FOREIGN KEY(store_id,organization_id,product_id) REFERENCES product(store_id,organization_id,id) ON DELETE CASCADE,
  CONSTRAINT product_costing_price_format CHECK(purchase_price IS NULL OR (length(purchase_price)<=14 AND purchase_price GLOB '[0-9]*' AND purchase_currency IS NOT NULL)),
  CONSTRAINT product_costing_currency_format CHECK(purchase_currency IS NULL OR (length(purchase_currency)=3 AND purchase_currency=upper(purchase_currency) AND purchase_currency GLOB '[A-Z][A-Z][A-Z]')),
  CONSTRAINT product_costing_fee_format CHECK(label_fee IS NULL OR (length(label_fee)<=14 AND label_fee GLOB '[0-9]*')),
  CONSTRAINT product_costing_list_price_format CHECK(list_price IS NULL OR (length(list_price)<=14 AND list_price GLOB '[0-9]*')),
  CONSTRAINT product_costing_rate_format CHECK((promo_discount IS NULL OR (length(promo_discount)<=8 AND promo_discount GLOB '[0-9]*' AND CAST(promo_discount AS REAL) BETWEEN 0 AND 1)) AND (ad_budget_rate IS NULL OR (length(ad_budget_rate)<=8 AND ad_budget_rate GLOB '[0-9]*' AND CAST(ad_budget_rate AS REAL) BETWEEN 0 AND 1)) AND (commission_rate IS NULL OR (length(commission_rate)<=8 AND commission_rate GLOB '[0-9]*' AND CAST(commission_rate AS REAL) BETWEEN 0 AND 1))),
  CONSTRAINT product_costing_weight_valid CHECK(weight_grams IS NULL OR (weight_grams>0 AND weight_grams<=3000000)),
  CONSTRAINT product_costing_source_length CHECK(supply_source IS NULL OR (length(supply_source) BETWEEN 1 AND 200)),
  CONSTRAINT product_costing_window_valid CHECK(valid_from>=0 AND (valid_to IS NULL OR valid_to>valid_from)),
  CONSTRAINT product_costing_updated_valid CHECK(updated_at>=0 AND length(updated_by)>0)
)
```

### 63. `product_category_attribute`

用途：类目属性名称缓存。

字段：
- `description_category_id`：`TEXT` (PK)
- `type_id`：`TEXT` (PK)
- `language`：`TEXT` (PK)
- `attribute_id`：`TEXT` (PK)
- `name`：`TEXT`
- `observed_at`：`INTEGER`

```sql
CREATE TABLE product_category_attribute (
  description_category_id TEXT NOT NULL,
  type_id TEXT NOT NULL,
  language TEXT NOT NULL CHECK (language IN ('RU','EN','ZH_HANS')),
  attribute_id TEXT NOT NULL,
  name TEXT NOT NULL,
  observed_at INTEGER NOT NULL,
  PRIMARY KEY (description_category_id, type_id, language, attribute_id)
)
```

### 64. `posting_cost_snapshot`

用途：包裹使用的商品成本快照。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `posting_number`：`TEXT`
- `product_id`：`TEXT` (FK)
- `costing_id`：`TEXT` (FK)
- `quantity`：`INTEGER`
- `purchase_price`：`TEXT`
- `purchase_currency`：`TEXT`
- `label_fee`：`TEXT`
- `weight_grams`：`INTEGER`
- `supply_source`：`TEXT`
- `captured_at`：`INTEGER`

外键：
- `costing_id` → `product_costing.id`，删除时 `NO ACTION`
- `store_id` → `product.store_id`，删除时 `CASCADE`
- `organization_id` → `product.organization_id`，删除时 `CASCADE`
- `product_id` → `product.id`，删除时 `CASCADE`

```sql
CREATE TABLE posting_cost_snapshot (
  id text PRIMARY KEY NOT NULL,
  organization_id text NOT NULL, store_id text NOT NULL, posting_number text NOT NULL,
  product_id text NOT NULL,
  costing_id text NOT NULL,
  quantity integer NOT NULL,
  purchase_price text NOT NULL, purchase_currency text NOT NULL,
  label_fee text, weight_grams integer, supply_source text,
  captured_at integer NOT NULL,
  FOREIGN KEY(store_id,organization_id,product_id) REFERENCES product(store_id,organization_id,id) ON DELETE CASCADE,
  FOREIGN KEY(costing_id) REFERENCES product_costing(id),
  CONSTRAINT posting_cost_snapshot_quantity_valid CHECK(quantity>0 AND quantity<=100000),
  CONSTRAINT posting_cost_snapshot_price_format CHECK(length(purchase_price)<=14 AND purchase_price GLOB '[0-9]*'),
  CONSTRAINT posting_cost_snapshot_currency_format CHECK(length(purchase_currency)=3 AND purchase_currency=upper(purchase_currency) AND purchase_currency GLOB '[A-Z][A-Z][A-Z]'),
  CONSTRAINT posting_cost_snapshot_captured_valid CHECK(captured_at>=0)
)
```

## 订单与包裹

### 65. `posting`

用途：FBS/FBO/FBP 包裹统一当前投影。

字段：
- `fulfillment_type`：`TEXT` (PK)
- `posting_number`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (PK/FK)
- `order_id`：`TEXT`
- `order_number`：`TEXT`
- `list_facts`：`TEXT`
- `list_observed_at`：`INTEGER`
- `detail_facts`：`TEXT`
- `detail_observed_at`：`INTEGER`
- `detail_epoch`：`INTEGER`
- `detail_generation`：`INTEGER`
- `detail_revision`：`INTEGER`
- `detail_state`：`TEXT`
- `detail_attempt`：`INTEGER`
- `detail_due_at`：`INTEGER`
- `detail_error`：`TEXT`
- `order_at`：`INTEGER`
- `order_time_source`：`TEXT`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE posting (
 fulfillment_type text NOT NULL CHECK(fulfillment_type IN ('fbs','fbo','fbp')),
 posting_number text NOT NULL,
 organization_id text NOT NULL,
 store_id text NOT NULL,
 order_id text NOT NULL,
 order_number text NOT NULL,
 list_facts text,
 list_observed_at integer,
 detail_facts text,
 detail_observed_at integer,
 detail_epoch integer NOT NULL,
 detail_generation integer NOT NULL,
 detail_revision integer NOT NULL DEFAULT 0,
 detail_state text NOT NULL DEFAULT 'pending',
 detail_attempt integer NOT NULL DEFAULT 0,
 detail_due_at integer NOT NULL,
 detail_error text, order_at INTEGER, order_time_source TEXT CONSTRAINT posting_order_time_source_valid CHECK(order_time_source IN ('order_date','created_at','in_process_at')),
 PRIMARY KEY(store_id,fulfillment_type,posting_number),
 FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE,
 CONSTRAINT posting_list_json CHECK(list_facts IS NULL OR (json_valid(list_facts) AND json_type(list_facts)='object')),
 CONSTRAINT posting_detail_json CHECK(detail_facts IS NULL OR (json_valid(detail_facts) AND json_type(detail_facts)='object')),
 CONSTRAINT posting_detail_state_valid CHECK(detail_state IN ('pending','complete','error')),
 CONSTRAINT posting_detail_counters_valid CHECK(detail_epoch>0 AND detail_generation>0 AND detail_revision>=0 AND detail_attempt BETWEEN 0 AND 3)
)
```

### 66. `posting_observation`

用途：包裹列表/详情观察历史。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `fulfillment_type`：`TEXT` (FK)
- `posting_number`：`TEXT` (FK)
- `source`：`TEXT`
- `facts`：`TEXT`
- `observed_at`：`INTEGER`

外键：
- `store_id` → `posting.store_id`，删除时 `CASCADE`
- `organization_id` → `posting.organization_id`，删除时 `CASCADE`
- `fulfillment_type` → `posting.fulfillment_type`，删除时 `CASCADE`
- `posting_number` → `posting.posting_number`，删除时 `CASCADE`

```sql
CREATE TABLE posting_observation (
 id text PRIMARY KEY NOT NULL,
 organization_id text NOT NULL,
 store_id text NOT NULL,
 fulfillment_type text NOT NULL CHECK(fulfillment_type IN ('fbs','fbo','fbp')),
 posting_number text NOT NULL,
 source text NOT NULL CHECK(source IN ('list','details')),
 facts text NOT NULL CHECK(json_valid(facts) AND json_type(facts)='object'),
 observed_at integer NOT NULL,
 FOREIGN KEY(store_id,organization_id,fulfillment_type,posting_number) REFERENCES posting(store_id,organization_id,fulfillment_type,posting_number) ON DELETE CASCADE
)
```

### 67. `posting_sync_window`

用途：包裹同步窗口，按 source 区分 FBS/FBO/FBP。

字段：
- `store_id`：`TEXT` (PK/FK)
- `source`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `epoch`：`INTEGER`
- `generation`：`INTEGER`
- `revision`：`INTEGER`
- `history_start`：`INTEGER`
- `since`：`INTEGER`
- `to`：`INTEGER`
- `cursor`：`TEXT`
- `recent_cursors`：`TEXT`
- `state`：`TEXT`
- `due_at`：`INTEGER`
- `last_kind`：`TEXT`
- `last_completed_to`：`INTEGER`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE posting_sync_window (
 store_id text NOT NULL,
 source text NOT NULL CHECK(source IN ('fbs_postings','fbo_postings','fbp_postings')),
 organization_id text NOT NULL,
 epoch integer NOT NULL,
 generation integer NOT NULL DEFAULT 1,
 revision integer NOT NULL DEFAULT 0,
 history_start integer NOT NULL,
 since integer NOT NULL,
 "to" integer NOT NULL,
 cursor text,
 recent_cursors text NOT NULL DEFAULT '[]',
 state text NOT NULL DEFAULT 'active',
 due_at integer NOT NULL,
 last_kind text NOT NULL DEFAULT 'details',
 last_completed_to integer,
 PRIMARY KEY(store_id,source),
 FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE,
 CONSTRAINT posting_window_counters_valid CHECK(epoch>0 AND generation>0 AND revision>=0),
 CONSTRAINT posting_window_bounds_valid CHECK("to">since AND "to"-since<=2678400000 AND history_start<=since),
 CONSTRAINT posting_window_state_valid CHECK(state IN ('active','waiting') AND last_kind IN ('list','details')),
 CONSTRAINT posting_window_history_valid CHECK(json_valid(recent_cursors) AND json_type(recent_cursors)='array' AND json_array_length(recent_cursors)<=8)
)
```

## 核算

### 68. `accounting_rule`

用途：店铺核算规则。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `effective_at`：`INTEGER`
- `valid_from`：`TEXT`
- `inputs`：`TEXT`
- `created_at`：`INTEGER`
- `created_by`：`TEXT`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE accounting_rule (
  id TEXT PRIMARY KEY NOT NULL,
  organization_id TEXT NOT NULL, store_id TEXT NOT NULL,
  effective_at INTEGER NOT NULL, valid_from TEXT NOT NULL,
  inputs TEXT NOT NULL CHECK(json_valid(inputs) AND json_type(inputs)='object'),
  created_at INTEGER NOT NULL, created_by TEXT NOT NULL,
  FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE,
  UNIQUE(store_id,effective_at)
)
```

### 69. `accounting_expense`

用途：店铺费用。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (FK)
- `expense_date`：`TEXT`
- `category`：`TEXT`
- `amount_cents`：`INTEGER`
- `note`：`TEXT`
- `created_at`：`INTEGER`
- `created_by`：`TEXT`
- `voided_at`：`INTEGER`
- `voided_by`：`TEXT`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE accounting_expense (
  id TEXT PRIMARY KEY NOT NULL, organization_id TEXT NOT NULL, store_id TEXT NOT NULL,
  expense_date TEXT NOT NULL, category TEXT NOT NULL CHECK(category IN ('advertising','other')),
  amount_cents INTEGER NOT NULL CHECK(amount_cents>0), note TEXT NOT NULL CHECK(length(note) BETWEEN 1 AND 200),
  created_at INTEGER NOT NULL, created_by TEXT NOT NULL, voided_at INTEGER, voided_by TEXT,
  FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE,
  CHECK((voided_at IS NULL)=(voided_by IS NULL))
)
```

### 70. `accounting_posting_basis`

用途：包裹冻结核算依据。

字段：
- `organization_id`：`TEXT` (FK)
- `store_id`：`TEXT` (PK/FK)
- `fulfillment`：`TEXT` (PK)
- `posting_number`：`TEXT` (PK)
- `sale_identity`：`TEXT`
- `inputs`：`TEXT`
- `captured_at`：`INTEGER`
- `captured_by`：`TEXT`

外键：
- `store_id` → `store.id`，删除时 `CASCADE`
- `organization_id` → `store.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE accounting_posting_basis (
  organization_id TEXT NOT NULL, store_id TEXT NOT NULL, fulfillment TEXT NOT NULL CHECK(fulfillment IN ('fbs','fbo','fbp')),
  posting_number TEXT NOT NULL,
  sale_identity TEXT NOT NULL,
  inputs TEXT NOT NULL CHECK(json_valid(inputs) AND json_type(inputs)='object'),
  captured_at INTEGER NOT NULL, captured_by TEXT NOT NULL,
  PRIMARY KEY(store_id,fulfillment,posting_number),
  FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE
)
```

## 回复策略

### 71. `reply_policy`

用途：回复策略当前版本与发布指针。

字段：
- `organization_id`：`TEXT` (PK/FK)
- `id`：`TEXT` (PK)
- `kind`：`TEXT`
- `version`：`INTEGER`
- `draft_revision`：`INTEGER`
- `tested_revision`：`INTEGER`
- `tested_time_zone`：`TEXT`
- `draft_base_revision`：`INTEGER`
- `draft_rollback_of`：`INTEGER`
- `draft_config`：`TEXT`
- `published_revision`：`INTEGER`
- `enabled`：`INTEGER`
- `published_by`：`TEXT`
- `published_at`：`INTEGER`
- `published_request_id`：`TEXT`
- `published_time_zone`：`TEXT`
- `updated_at`：`INTEGER`

外键：
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE `reply_policy` (
	`organization_id` text NOT NULL,
	`id` text NOT NULL,
	`kind` text NOT NULL,
	`version` integer NOT NULL,
	`draft_revision` integer NOT NULL,
	`tested_revision` integer,
	`tested_time_zone` text,
	`draft_base_revision` integer,
	`draft_rollback_of` integer,
	`draft_config` text NOT NULL,
	`published_revision` integer,
	`enabled` integer DEFAULT false NOT NULL,
	`published_by` text,
	`published_at` integer,
	`published_request_id` text,
	`published_time_zone` text,
	`updated_at` integer NOT NULL,
	PRIMARY KEY(`organization_id`, `id`),
	FOREIGN KEY (`organization_id`) REFERENCES `organization`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "reply_policy_kind_valid" CHECK("reply_policy"."kind" IN ('automatic','notification') AND json_valid("reply_policy"."draft_config") AND json_extract("reply_policy"."draft_config",'$.kind')="reply_policy"."kind"),
	CONSTRAINT "reply_policy_versions_valid" CHECK(typeof("reply_policy"."version")='integer' AND "reply_policy"."version" BETWEEN 1 AND 9007199254740991
    AND typeof("reply_policy"."draft_revision")='integer' AND "reply_policy"."draft_revision" BETWEEN 1 AND "reply_policy"."version"
    AND ("reply_policy"."tested_revision" IS NULL OR "reply_policy"."tested_revision"="reply_policy"."draft_revision")
    AND ("reply_policy"."published_revision" IS NULL OR "reply_policy"."published_revision" BETWEEN 1 AND "reply_policy"."version")),
	CONSTRAINT "reply_policy_enabled_valid" CHECK("reply_policy"."enabled" IN (0,1) AND ("reply_policy"."enabled"=0 OR "reply_policy"."published_revision" IS NOT NULL))
)
```

### 72. `policy_version`

用途：不可变回复策略版本。

字段：
- `organization_id`：`TEXT` (PK/FK)
- `policy_id`：`TEXT` (PK/FK)
- `revision`：`INTEGER` (PK)
- `schema_version`：`INTEGER`
- `config`：`TEXT`
- `time_zone`：`TEXT`
- `published_by`：`TEXT`
- `published_at`：`INTEGER`
- `request_id`：`TEXT`
- `rollback_of`：`INTEGER`

外键：
- `organization_id` → `reply_policy.organization_id`，删除时 `CASCADE`
- `policy_id` → `reply_policy.id`，删除时 `CASCADE`

```sql
CREATE TABLE `policy_version` (
	`organization_id` text NOT NULL,
	`policy_id` text NOT NULL,
	`revision` integer NOT NULL,
	`schema_version` integer NOT NULL,
	`config` text NOT NULL,
	`time_zone` text NOT NULL,
	`published_by` text NOT NULL,
	`published_at` integer NOT NULL,
	`request_id` text NOT NULL,
	`rollback_of` integer,
	PRIMARY KEY(`organization_id`, `policy_id`, `revision`),
	FOREIGN KEY (`organization_id`,`policy_id`) REFERENCES `reply_policy`(`organization_id`,`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "policy_version_content_valid" CHECK(json_valid("policy_version"."config") AND "policy_version"."schema_version"=1 AND "policy_version"."revision">0)
)
```

### 73. `reply_policy_audit_event`

用途：回复策略操作审计。

字段：
- `id`：`TEXT` (PK)
- `request_id`：`TEXT`
- `organization_id`：`TEXT`
- `policy_id`：`TEXT`
- `actor_user_id`：`TEXT`
- `action`：`TEXT`
- `outcome`：`TEXT`
- `expected_version`：`INTEGER`
- `created_at`：`INTEGER`

```sql
CREATE TABLE `reply_policy_audit_event` (
	`id` text PRIMARY KEY NOT NULL,
	`request_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`policy_id` text NOT NULL,
	`actor_user_id` text NOT NULL,
	`action` text NOT NULL,
	`outcome` text NOT NULL,
	`expected_version` integer NOT NULL,
	`created_at` integer NOT NULL
)
```

## 导出与运行配置

### 74. `export_job`

用途：导出任务、租约和结果。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `requester_user_id`：`TEXT`
- `requester_member_id`：`TEXT`
- `kind`：`TEXT`
- `scope`：`TEXT`
- `filters`：`TEXT`
- `selected_ids`：`TEXT`
- `frozen_store_ids`：`TEXT`
- `filter_hash`：`TEXT`
- `state`：`TEXT`
- `revision`：`INTEGER`
- `snapshot_at`：`INTEGER`
- `row_count`：`INTEGER`
- `object_key`：`TEXT`
- `file_bytes`：`INTEGER`
- `file_hash`：`TEXT`
- `expires_at`：`INTEGER`
- `due_at`：`INTEGER`
- `lease_token`：`TEXT`
- `lease_until`：`INTEGER`
- `error_code`：`TEXT`
- `created_at`：`INTEGER`
- `updated_at`：`INTEGER`

外键：
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE `export_job` (
	`id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`requester_user_id` text NOT NULL,
	`requester_member_id` text NOT NULL,
	`kind` text NOT NULL,
	`scope` text NOT NULL,
	`filters` text NOT NULL,
	`selected_ids` text,
	`frozen_store_ids` text NOT NULL,
	`filter_hash` text NOT NULL,
	`state` text NOT NULL,
	`revision` integer NOT NULL,
	`snapshot_at` integer NOT NULL,
	`row_count` integer,
	`object_key` text,
	`file_bytes` integer,
	`file_hash` text,
	`expires_at` integer NOT NULL,
	`due_at` integer,
	`lease_token` text,
	`lease_until` integer,
	`error_code` text,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`organization_id`) REFERENCES `organization`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "export_job_kind_scope_valid" CHECK("export_job"."kind" IN ('conversations','messages') AND "export_job"."scope" IN ('all','page','selected') AND json_valid("export_job"."filters") AND json_type("export_job"."filters")='object' AND json_valid("export_job"."frozen_store_ids") AND json_type("export_job"."frozen_store_ids")='array' AND json_array_length("export_job"."frozen_store_ids")>=1 AND length(CAST("export_job"."frozen_store_ids" AS BLOB))<=32768 AND (("export_job"."scope"='all' AND "export_job"."selected_ids" IS NULL) OR ("export_job"."scope" IN ('page','selected') AND json_valid("export_job"."selected_ids") AND json_type("export_job"."selected_ids")='array' AND json_array_length("export_job"."selected_ids") BETWEEN 1 AND 100))),
	CONSTRAINT "export_job_state_valid" CHECK("export_job"."state" IN ('queued','snapshotting','generating','ready','failed','canceled','expired') AND typeof("export_job"."revision")='integer' AND "export_job"."revision" BETWEEN 0 AND 9007199254740991),
	CONSTRAINT "export_job_hash_valid" CHECK(length("export_job"."filter_hash")=64 AND "export_job"."filter_hash" NOT GLOB '*[^0-9a-f]*' AND ("export_job"."file_hash" IS NULL OR (length("export_job"."file_hash")=64 AND "export_job"."file_hash" NOT GLOB '*[^0-9a-f]*'))),
	CONSTRAINT "export_job_result_valid" CHECK(("export_job"."state"='ready' AND "export_job"."row_count" BETWEEN 0 AND 100000 AND "export_job"."object_key" IS NOT NULL AND "export_job"."file_bytes" BETWEEN 1 AND 1073741824 AND "export_job"."file_hash" IS NOT NULL AND "export_job"."error_code" IS NULL) OR ("export_job"."state"<>'ready' AND "export_job"."object_key" IS NULL AND "export_job"."file_bytes" IS NULL AND "export_job"."file_hash" IS NULL AND ("export_job"."row_count" IS NULL OR "export_job"."row_count" BETWEEN 0 AND 100001))),
	CONSTRAINT "export_job_lease_valid" CHECK(("export_job"."lease_token" IS NULL AND "export_job"."lease_until" IS NULL) OR ("export_job"."lease_token" IS NOT NULL AND length("export_job"."lease_token") BETWEEN 1 AND 256 AND "export_job"."lease_until" IS NOT NULL)),
	CONSTRAINT "export_job_time_valid" CHECK("export_job"."snapshot_at" BETWEEN 0 AND 8640000000000000 AND "export_job"."created_at"="export_job"."snapshot_at" AND "export_job"."updated_at" BETWEEN "export_job"."created_at" AND 8640000000000000 AND "export_job"."expires_at">"export_job"."created_at" AND "export_job"."expires_at"<=8640000000000000 AND ("export_job"."due_at" IS NULL OR "export_job"."due_at" BETWEEN 0 AND 8640000000000000) AND ("export_job"."lease_until" IS NULL OR "export_job"."lease_until" BETWEEN 0 AND 8640000000000000))
)
```

### 75. `export_row`

用途：导出任务的行投影。

字段：
- `job_id`：`TEXT` (PK/FK)
- `organization_id`：`TEXT` (FK)
- `ordinal`：`INTEGER` (PK)
- `store_id`：`TEXT`
- `conversation_id`：`TEXT`
- `payload`：`TEXT`
- `created_at`：`INTEGER`

外键：
- `job_id` → `export_job.id`，删除时 `CASCADE`
- `organization_id` → `export_job.organization_id`，删除时 `CASCADE`

```sql
CREATE TABLE `export_row` (
	`job_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`ordinal` integer NOT NULL,
	`store_id` text NOT NULL,
	`conversation_id` text NOT NULL,
	`payload` text NOT NULL,
	`created_at` integer NOT NULL,
	PRIMARY KEY(`job_id`, `ordinal`),
	FOREIGN KEY (`job_id`,`organization_id`) REFERENCES `export_job`(`id`,`organization_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "export_row_valid" CHECK(typeof("export_row"."ordinal")='integer' AND "export_row"."ordinal" BETWEEN 1 AND 100000 AND json_valid("export_row"."payload") AND json_type("export_row"."payload")='object' AND length(CAST("export_row"."payload" AS BLOB)) BETWEEN 2 AND 1048576 AND "export_row"."created_at" BETWEEN 0 AND 8640000000000000)
)
```

### 76. `conversation_export_audit`

用途：会话导出审计。

字段：
- `id`：`TEXT` (PK)
- `organization_id`：`TEXT` (FK)
- `actor_user_id`：`TEXT`
- `actor_member_id`：`TEXT`
- `kind`：`TEXT`
- `scope`：`TEXT`
- `filters`：`TEXT`
- `selected_ids`：`TEXT`
- `filter_hash`：`TEXT`
- `selected_count`：`INTEGER`
- `snapshot_at`：`INTEGER`
- `row_count`：`INTEGER`
- `file_bytes`：`INTEGER`
- `file_hash`：`TEXT`
- `created_at`：`INTEGER`

外键：
- `organization_id` → `organization.id`，删除时 `CASCADE`

```sql
CREATE TABLE `conversation_export_audit` (
	`id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`actor_user_id` text NOT NULL,
	`actor_member_id` text NOT NULL,
	`kind` text NOT NULL,
	`scope` text NOT NULL,
	`filters` text NOT NULL,
	`selected_ids` text,
	`filter_hash` text NOT NULL,
	`selected_count` integer NOT NULL,
	`snapshot_at` integer NOT NULL,
	`row_count` integer NOT NULL,
	`file_bytes` integer NOT NULL,
	`file_hash` text NOT NULL,
	`created_at` integer NOT NULL,
	FOREIGN KEY (`organization_id`) REFERENCES `organization`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "conversation_export_audit_kind_valid" CHECK("conversation_export_audit"."kind" IN ('conversations','messages') AND "conversation_export_audit"."scope" IN ('all','page','selected')),
	CONSTRAINT "conversation_export_audit_scope_valid" CHECK(json_valid("conversation_export_audit"."filters") AND json_type("conversation_export_audit"."filters")='object' AND length(CAST("conversation_export_audit"."filters" AS BLOB)) BETWEEN 2 AND 4096 AND (("conversation_export_audit"."scope"='all' AND "conversation_export_audit"."selected_ids" IS NULL AND "conversation_export_audit"."selected_count"=0) OR ("conversation_export_audit"."scope" IN ('page','selected') AND json_valid("conversation_export_audit"."selected_ids") AND json_type("conversation_export_audit"."selected_ids")='array' AND json_array_length("conversation_export_audit"."selected_ids")="conversation_export_audit"."selected_count" AND "conversation_export_audit"."selected_count" BETWEEN 1 AND 100 AND length(CAST("conversation_export_audit"."selected_ids" AS BLOB)) BETWEEN 3 AND 32768))),
	CONSTRAINT "conversation_export_audit_hash_valid" CHECK(length("conversation_export_audit"."filter_hash")=64 AND "conversation_export_audit"."filter_hash" NOT GLOB '*[^0-9a-f]*' AND length("conversation_export_audit"."file_hash")=64 AND "conversation_export_audit"."file_hash" NOT GLOB '*[^0-9a-f]*'),
	CONSTRAINT "conversation_export_audit_counts_valid" CHECK(typeof("conversation_export_audit"."selected_count")='integer' AND "conversation_export_audit"."selected_count" BETWEEN 0 AND 100 AND typeof("conversation_export_audit"."row_count")='integer' AND "conversation_export_audit"."row_count" BETWEEN 0 AND 5000 AND typeof("conversation_export_audit"."file_bytes")='integer' AND "conversation_export_audit"."file_bytes" BETWEEN 1 AND 8388608),
	CONSTRAINT "conversation_export_audit_time_valid" CHECK(typeof("conversation_export_audit"."snapshot_at")='integer' AND "conversation_export_audit"."snapshot_at" BETWEEN 0 AND 8640000000000000 AND typeof("conversation_export_audit"."created_at")='integer' AND "conversation_export_audit"."created_at" BETWEEN "conversation_export_audit"."snapshot_at" AND 8640000000000000)
)
```

### 77. `bootstrap_installation`

用途：首次安装状态。

字段：
- `id`：`INTEGER` (PK)
- `claim_id`：`TEXT`
- `expected_user_id`：`TEXT`
- `expected_organization_id`：`TEXT`
- `expected_member_id`：`TEXT`
- `email`：`TEXT`
- `name`：`TEXT`
- `organization_name`：`TEXT`
- `state`：`TEXT`
- `execution_id`：`TEXT`
- `lease_until`：`INTEGER`
- `verification_requested_at`：`INTEGER`
- `user_id`：`TEXT`
- `organization_id`：`TEXT`
- `created_at`：`INTEGER`
- `updated_at`：`INTEGER`

```sql
CREATE TABLE `bootstrap_installation` (
	`id` integer PRIMARY KEY NOT NULL,
	`claim_id` text NOT NULL,
	`expected_user_id` text NOT NULL,
	`expected_organization_id` text NOT NULL,
	`expected_member_id` text NOT NULL,
	`email` text NOT NULL,
	`name` text NOT NULL,
	`organization_name` text NOT NULL,
	`state` text NOT NULL,
	`execution_id` text,
	`lease_until` integer DEFAULT 0 NOT NULL,
	`verification_requested_at` integer,
	`user_id` text,
	`organization_id` text,
	`created_at` integer NOT NULL,
	`updated_at` integer NOT NULL,
	CONSTRAINT "bootstrap_singleton" CHECK("bootstrap_installation"."id" = 1),
	CONSTRAINT "bootstrap_state" CHECK("bootstrap_installation"."state" IN ('provisioning', 'initialized'))
)
```

### 78. `runtime_agent_binding`

用途：Agent 运行绑定。

字段：
- `instance_id`：`TEXT` (PK)
- `kind`：`TEXT`
- `run_id`：`TEXT`
- `uid`：`TEXT`
- `definition`：`TEXT`
- `fingerprint`：`TEXT`
- `receipt`：`TEXT`
- `created_at`：`INTEGER`

```sql
CREATE TABLE runtime_agent_binding (
  instance_id TEXT PRIMARY KEY NOT NULL,
  kind TEXT NOT NULL CONSTRAINT runtime_agent_binding_kind CHECK(kind IN ('reply-test','support')),
  run_id TEXT NOT NULL,
  uid TEXT NOT NULL,
  definition TEXT NOT NULL CONSTRAINT runtime_agent_binding_definition CHECK(json_valid(definition)),
  fingerprint TEXT NOT NULL,
  receipt TEXT CONSTRAINT runtime_agent_binding_receipt CHECK(receipt IS NULL OR json_valid(receipt)),
  created_at INTEGER NOT NULL
)
```

### 79. `runtime_platform_setting`

用途：平台运行设置。

字段：
- `key`：`TEXT` (PK)
- `value`：`TEXT`

```sql
CREATE TABLE runtime_platform_setting (key TEXT PRIMARY KEY NOT NULL,value TEXT NOT NULL)
```

