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
);
--> statement-breakpoint
CREATE TABLE accounting_expense (
  id TEXT PRIMARY KEY NOT NULL, organization_id TEXT NOT NULL, store_id TEXT NOT NULL,
  expense_date TEXT NOT NULL, category TEXT NOT NULL CHECK(category IN ('advertising','other')),
  amount_cents INTEGER NOT NULL CHECK(amount_cents>0), note TEXT NOT NULL CHECK(length(note) BETWEEN 1 AND 200),
  created_at INTEGER NOT NULL, created_by TEXT NOT NULL, voided_at INTEGER, voided_by TEXT,
  FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE,
  CHECK((voided_at IS NULL)=(voided_by IS NULL))
);
--> statement-breakpoint
CREATE TABLE accounting_posting_basis (
  organization_id TEXT NOT NULL, store_id TEXT NOT NULL, fulfillment TEXT NOT NULL CHECK(fulfillment IN ('fbs','fbo','fbp')),
  posting_number TEXT NOT NULL,
  sale_identity TEXT NOT NULL,
  inputs TEXT NOT NULL CHECK(json_valid(inputs) AND json_type(inputs)='object'),
  captured_at INTEGER NOT NULL, captured_by TEXT NOT NULL,
  PRIMARY KEY(store_id,fulfillment,posting_number),
  FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE
);
--> statement-breakpoint
CREATE TABLE accounting_rule (
  id TEXT PRIMARY KEY NOT NULL,
  organization_id TEXT NOT NULL, store_id TEXT NOT NULL,
  effective_at INTEGER NOT NULL, valid_from TEXT NOT NULL,
  inputs TEXT NOT NULL CHECK(json_valid(inputs) AND json_type(inputs)='object'),
  created_at INTEGER NOT NULL, created_by TEXT NOT NULL,
  FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE,
  UNIQUE(store_id,effective_at)
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE `ai_loop_snapshot` (
	`run_id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`conversation_id` text NOT NULL,
	`payload` text NOT NULL,
	`created_at` integer NOT NULL,
	CONSTRAINT "ai_loop_snapshot_payload_valid" CHECK(json_valid(`payload`) AND json_type(`payload`)='object' AND length(CAST(`payload` AS BLOB)) BETWEEN 2 AND 65536)
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE company_ai_model_audit (
  id TEXT PRIMARY KEY,
  request_id TEXT NOT NULL,
  organization_id TEXT NOT NULL REFERENCES organization(id) ON DELETE CASCADE,
  actor_user_id TEXT NOT NULL,
  action TEXT NOT NULL CHECK(action IN ('save','test')),
  revision INTEGER NOT NULL,
  outcome TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE company_ai_model_test (
  organization_id TEXT PRIMARY KEY REFERENCES organization(id) ON DELETE CASCADE,
  revision INTEGER NOT NULL,
  attempt_id TEXT NOT NULL,
  status TEXT NOT NULL CHECK(status IN ('pending','passed','failed')),
  tested_at INTEGER NOT NULL,
  next_test_at INTEGER NOT NULL
, failure_code TEXT
  CHECK(failure_code IS NULL OR failure_code IN ('credentials_unavailable','url_rejected','unauthorized','forbidden','not_found','request_rejected','rate_limited','provider_unavailable','redirect_refused','timed_out','network_error','invalid_response','output_limit','tool_call_missing','tool_call_invalid','test_failed')), provider_status INTEGER
  CHECK(provider_status IS NULL OR (typeof(provider_status)='integer' AND provider_status BETWEEN 100 AND 599)));
--> statement-breakpoint
CREATE TABLE `company_ai_reception_default` (
	`organization_id` text PRIMARY KEY NOT NULL,
	`enabled` integer NOT NULL,
	`updated_at` integer NOT NULL,
	`updated_by` text NOT NULL,
	CONSTRAINT "company_ai_reception_default_enabled_valid" CHECK(`enabled` IN (0,1)),
	CONSTRAINT "company_ai_reception_default_time_valid" CHECK(typeof(`updated_at`)='integer' AND `updated_at` BETWEEN 0 AND 8640000000000000),
	FOREIGN KEY (`organization_id`) REFERENCES `organization`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE TABLE `company_settings` (
	`organization_id` text PRIMARY KEY NOT NULL,
	`time_zone` text NOT NULL,
	`version` integer NOT NULL,
	`updated_at` integer NOT NULL,
	FOREIGN KEY (`organization_id`) REFERENCES `organization`(`id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "company_settings_version_valid" CHECK(typeof("company_settings"."version")='integer' AND "company_settings"."version" BETWEEN 1 AND 9007199254740991)
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE `identity_audit_event` (
	`id` text PRIMARY KEY NOT NULL,
	`request_id` text NOT NULL,
	`action` text NOT NULL,
	`outcome` text NOT NULL,
	`actor_user_id` text,
	`organization_id` text,
	`created_at` integer NOT NULL
, `target_member_id` text, `before_role` text, `after_role` text);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE `invitation_flow` (
	`invitation_id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`member_id` text NOT NULL,
	`registration_user_id` text,
	`accepting_user_id` text,
	`completed_at` integer,
	`created_at` integer NOT NULL
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE VIRTUAL TABLE knowledge_text_search USING fts5(
  organization_id UNINDEXED,
  document_id UNINDEXED,
  revision UNINDEXED,
  chunk_id UNINDEXED,
  title,
  body,
  tokenize='trigram'
);
--> statement-breakpoint
CREATE TABLE `member` (
	`id` text PRIMARY KEY NOT NULL,
	`organization_id` text NOT NULL,
	`user_id` text NOT NULL,
	`role` text DEFAULT 'member' NOT NULL,
	`created_at` integer NOT NULL,
	FOREIGN KEY (`organization_id`) REFERENCES `organization`(`id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`user_id`) REFERENCES `user`(`id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE `message_append` (
	`conversation_id` text NOT NULL,
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`message_id` text NOT NULL,
	`sequence` integer NOT NULL,
	PRIMARY KEY(`conversation_id`, `sequence`),
	FOREIGN KEY (`message_id`,`organization_id`,`store_id`,`conversation_id`) REFERENCES `message`(`id`,`organization_id`,`store_id`,`conversation_id`) ON UPDATE no action ON DELETE cascade,
	CONSTRAINT "message_append_sequence_valid" CHECK(typeof("message_append"."sequence")='integer' AND "message_append"."sequence" BETWEEN 1 AND 9007199254740991)
);
--> statement-breakpoint
CREATE TABLE `organization` (
	`id` text PRIMARY KEY NOT NULL,
	`name` text NOT NULL,
	`slug` text NOT NULL,
	`logo` text,
	`created_at` integer NOT NULL,
	`metadata` text
);
--> statement-breakpoint
CREATE TABLE ozon_push_chat_head (
 conversation_id TEXT PRIMARY KEY NOT NULL,organization_id TEXT NOT NULL,store_id TEXT NOT NULL,message_id TEXT,push_event_id TEXT,observed_at INTEGER NOT NULL,
 FOREIGN KEY(conversation_id,organization_id,store_id) REFERENCES conversation(id,organization_id,store_id) ON DELETE CASCADE,
 FOREIGN KEY(message_id,organization_id,store_id,conversation_id) REFERENCES message(id,organization_id,store_id,conversation_id) ON DELETE CASCADE,
 FOREIGN KEY(push_event_id) REFERENCES ozon_push_event(id) ON DELETE CASCADE
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE ozon_push_live_message (
 message_id TEXT PRIMARY KEY NOT NULL,organization_id TEXT NOT NULL,store_id TEXT NOT NULL,conversation_id TEXT NOT NULL,push_event_id TEXT NOT NULL,observed_at INTEGER NOT NULL,
 FOREIGN KEY(message_id,organization_id,store_id,conversation_id) REFERENCES message(id,organization_id,store_id,conversation_id) ON DELETE CASCADE,
 FOREIGN KEY(push_event_id) REFERENCES ozon_push_event(id) ON DELETE CASCADE
);
