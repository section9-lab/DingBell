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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE product_alias (
 organization_id text NOT NULL,
 store_id text NOT NULL,
 kind text NOT NULL CHECK(kind IN ('sku','offer')),
 alias text NOT NULL,
 product_id text NOT NULL,
 source text NOT NULL CHECK(source IN ('list','details','merchant')),
 PRIMARY KEY(organization_id,store_id,kind,alias,product_id,source),
 FOREIGN KEY(store_id,organization_id,product_id) REFERENCES product(store_id,organization_id,id) ON DELETE CASCADE
);
--> statement-breakpoint
CREATE TABLE product_category_attribute (
  description_category_id TEXT NOT NULL,
  type_id TEXT NOT NULL,
  language TEXT NOT NULL CHECK (language IN ('RU','EN','ZH_HANS')),
  attribute_id TEXT NOT NULL,
  name TEXT NOT NULL,
  observed_at INTEGER NOT NULL,
  PRIMARY KEY (description_category_id, type_id, language, attribute_id)
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE "product_source_snapshot" (
 id TEXT PRIMARY KEY NOT NULL,
 organization_id TEXT NOT NULL,
 store_id TEXT NOT NULL,
 product_id TEXT NOT NULL,
 facts TEXT NOT NULL,
 observed_at INTEGER NOT NULL,
 FOREIGN KEY(store_id,organization_id,product_id) REFERENCES product(store_id,organization_id,id) ON UPDATE no action ON DELETE cascade,
 CONSTRAINT product_snapshot_facts_json CHECK(json_valid(facts) AND json_type(facts)='object')
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE `rate_limit` (
	`id` text PRIMARY KEY NOT NULL,
	`key` text NOT NULL,
	`count` integer NOT NULL,
	`last_request` integer NOT NULL
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE runtime_agent_binding (
  instance_id TEXT PRIMARY KEY NOT NULL,
  kind TEXT NOT NULL CONSTRAINT runtime_agent_binding_kind CHECK(kind IN ('reply-test','support')),
  run_id TEXT NOT NULL,
  uid TEXT NOT NULL,
  definition TEXT NOT NULL CONSTRAINT runtime_agent_binding_definition CHECK(json_valid(definition)),
  fingerprint TEXT NOT NULL,
  receipt TEXT CONSTRAINT runtime_agent_binding_receipt CHECK(receipt IS NULL OR json_valid(receipt)),
  created_at INTEGER NOT NULL
);
--> statement-breakpoint
CREATE TABLE runtime_platform_setting (key TEXT PRIMARY KEY NOT NULL,value TEXT NOT NULL);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE store_change_revision (
 store_id TEXT PRIMARY KEY NOT NULL,organization_id TEXT NOT NULL,revision INTEGER NOT NULL DEFAULT 1 CHECK(revision BETWEEN 1 AND 9007199254740991),
 message_status_revision INTEGER NOT NULL DEFAULT 0 CHECK(message_status_revision BETWEEN 0 AND 9007199254740991),
 FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE
);
--> statement-breakpoint
CREATE TABLE "store_coordinator" (
 store_id text PRIMARY KEY NOT NULL, organization_id text NOT NULL, fence integer NOT NULL DEFAULT 0,
 lease_source text, lease_token text, lease_until integer, commit_token text, blocked_until integer,
 FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE,
 CONSTRAINT store_coordinator_fence_valid CHECK(fence>=0),
 CONSTRAINT store_coordinator_lease_complete CHECK((lease_source IS NULL AND lease_token IS NULL AND lease_until IS NULL)
 OR (lease_source IS NOT NULL AND lease_source IN ('chat','products','fbs_postings','fbo_postings','fbp_postings') AND lease_token IS NOT NULL AND lease_until IS NOT NULL))
);
--> statement-breakpoint
CREATE TABLE `store_grant` (
	`organization_id` text NOT NULL,
	`store_id` text NOT NULL,
	`member_id` text NOT NULL,
	`created_at` integer NOT NULL,
	PRIMARY KEY(`store_id`, `member_id`),
	FOREIGN KEY (`store_id`,`organization_id`) REFERENCES `store`(`id`,`organization_id`) ON UPDATE no action ON DELETE cascade,
	FOREIGN KEY (`member_id`,`organization_id`) REFERENCES `member`(`id`,`organization_id`) ON UPDATE no action ON DELETE cascade
);
--> statement-breakpoint
CREATE TABLE store_push_endpoint (
 store_id TEXT PRIMARY KEY NOT NULL, organization_id TEXT NOT NULL, endpoint_id TEXT NOT NULL UNIQUE,
 revision INTEGER NOT NULL CHECK(revision>0),generation INTEGER NOT NULL CHECK(generation>0),
 mode TEXT NOT NULL CHECK(mode IN ('prepared','active','paused')),seller_id TEXT,observed_seller_id TEXT,
 secret_hash TEXT NOT NULL,key_version TEXT NOT NULL,nonce TEXT NOT NULL,ciphertext TEXT NOT NULL,
 last_ping_at INTEGER,last_received_at INTEGER,last_simulation_at INTEGER,last_processed_at INTEGER,cutover_at INTEGER,
 created_at INTEGER NOT NULL,updated_at INTEGER NOT NULL,
 FOREIGN KEY(store_id,organization_id) REFERENCES store(id,organization_id) ON DELETE CASCADE
);
--> statement-breakpoint
CREATE TABLE "store_sync_source" (
 store_id text NOT NULL, organization_id text NOT NULL, source text NOT NULL, enabled integer NOT NULL DEFAULT 0,
 epoch integer NOT NULL DEFAULT 0, credential_version integer, due_at integer NOT NULL, last_success_at integer,
 last_error text, failures integer NOT NULL DEFAULT 0, last_attempt_at integer, updated_at integer NOT NULL,
 PRIMARY KEY(store_id,source),FOREIGN KEY(store_id,organization_id) REFERENCES "store_coordinator"(store_id,organization_id) ON DELETE CASCADE,
 CONSTRAINT store_sync_source_valid CHECK(source IN ('chat','products','fbs_postings','fbo_postings','fbp_postings')),
 CONSTRAINT store_sync_source_counters_valid CHECK(epoch>=0 AND failures>=0)
);
--> statement-breakpoint
CREATE TABLE `sync_bootstrap` (
	`id` text PRIMARY KEY NOT NULL,
	`started_at` integer,
	`completed_at` integer,
	`last_error` text,
	CONSTRAINT "sync_bootstrap_time_valid" CHECK(
		("started_at" IS NULL OR typeof("started_at")='integer' AND "started_at" BETWEEN 0 AND 8640000000000000)
		AND ("completed_at" IS NULL OR typeof("completed_at")='integer' AND "completed_at" BETWEEN 0 AND 8640000000000000))
);
--> statement-breakpoint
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
);
--> statement-breakpoint
CREATE TABLE `user` (
	`id` text PRIMARY KEY NOT NULL,
	`name` text NOT NULL,
	`email` text NOT NULL,
	`email_verified` integer DEFAULT false NOT NULL,
	`image` text,
	`created_at` integer DEFAULT (cast(unixepoch('subsecond') * 1000 as integer)) NOT NULL,
	`updated_at` integer DEFAULT (cast(unixepoch('subsecond') * 1000 as integer)) NOT NULL
);
--> statement-breakpoint
CREATE TABLE `verification` (
	`id` text PRIMARY KEY NOT NULL,
	`identifier` text NOT NULL,
	`value` text NOT NULL,
	`expires_at` integer NOT NULL,
	`created_at` integer DEFAULT (cast(unixepoch('subsecond') * 1000 as integer)) NOT NULL,
	`updated_at` integer DEFAULT (cast(unixepoch('subsecond') * 1000 as integer)) NOT NULL
);
--> statement-breakpoint
CREATE INDEX `account_userId_idx` ON `account` (`user_id`);
--> statement-breakpoint
CREATE INDEX accounting_expense_period ON accounting_expense(organization_id,store_id,expense_date);
--> statement-breakpoint
CREATE INDEX accounting_rule_scope ON accounting_rule(organization_id,store_id,effective_at);
--> statement-breakpoint
CREATE INDEX `ai_dispatch_due_idx` ON `ai_dispatch` (`due_at`,`controller_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `ai_dispatch_run_unique` ON `ai_dispatch` (`run_id`);
--> statement-breakpoint
CREATE INDEX `ai_document_evidence_org_idx` ON `ai_document_evidence` (`organization_id`,`updated_at`);
--> statement-breakpoint
CREATE INDEX ai_execution_history_idx ON ai_execution(organization_id,created_at,id);
--> statement-breakpoint
CREATE INDEX ai_execution_repair_idx ON ai_execution(repair_due_at,id);
--> statement-breakpoint
CREATE INDEX `ai_fact_evidence_run_idx` ON `ai_fact_evidence` (`run_id`,`kind`,`ref`);
--> statement-breakpoint
CREATE UNIQUE INDEX `ai_fact_evidence_snapshot_unique` ON `ai_fact_evidence` (`run_id`,`kind`,`ref`,`snapshot_hash`);
--> statement-breakpoint
CREATE INDEX `ai_loop_snapshot_conversation_idx` ON `ai_loop_snapshot` (`organization_id`,`store_id`,`conversation_id`,`created_at`);
--> statement-breakpoint
CREATE UNIQUE INDEX `bootstrap_installation_claim_id_unique` ON `bootstrap_installation` (`claim_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `bootstrap_installation_expected_member_id_unique` ON `bootstrap_installation` (`expected_member_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `bootstrap_installation_expected_organization_id_unique` ON `bootstrap_installation` (`expected_organization_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `bootstrap_installation_expected_user_id_unique` ON `bootstrap_installation` (`expected_user_id`);
--> statement-breakpoint
CREATE INDEX company_ai_model_auth_session_org_idx
  ON company_ai_model_auth_session(organization_id,created_at);
--> statement-breakpoint
CREATE INDEX `company_settings_audit_organization_time_idx` ON `company_settings_audit_event` (`organization_id`,`created_at`,`id`);
--> statement-breakpoint
CREATE INDEX `company_settings_audit_request_idx` ON `company_settings_audit_event` (`request_id`);
--> statement-breakpoint
CREATE INDEX conversation_activity_org_time_idx
ON conversation_control_event(organization_id,projected_at,controller_id,sequence);
--> statement-breakpoint
CREATE UNIQUE INDEX `conversation_control_command_unique` ON `conversation_control_event` (`controller_id`,`command_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `conversation_control_id_unique` ON `conversation_control` (`controller_id`);
--> statement-breakpoint
CREATE INDEX `conversation_control_repair_idx` ON `conversation_control` (`repair_due_at`,`controller_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `conversation_control_scope_unique` ON `conversation_control` (`controller_id`,`organization_id`,`store_id`,`conversation_id`);
--> statement-breakpoint
CREATE INDEX `conversation_export_audit_actor_time_idx` ON `conversation_export_audit` (`actor_member_id`,`created_at`,`id`);
--> statement-breakpoint
CREATE INDEX `conversation_export_audit_company_time_idx` ON `conversation_export_audit` (`organization_id`,`created_at`,`id`);
--> statement-breakpoint
CREATE INDEX `conversation_org_thread_idx` ON `conversation` (`organization_id`,`platform_thread_id`,`last_message_at`,`id`);
--> statement-breakpoint
CREATE INDEX `conversation_org_time_idx` ON `conversation` (`organization_id`,`last_message_at`,`id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `conversation_platform_thread_unique` ON `conversation` (`store_id`,`channel_type`,`platform_thread_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `conversation_scope_unique` ON `conversation` (`id`,`organization_id`,`store_id`);
--> statement-breakpoint
CREATE INDEX `conversation_store_thread_idx` ON `conversation` (`store_id`,`organization_id`,`platform_thread_id`);
--> statement-breakpoint
CREATE INDEX `conversation_store_time_idx` ON `conversation` (`organization_id`,`store_id`,`last_message_at`,`id`);
--> statement-breakpoint
CREATE INDEX `export_job_claim_idx` ON `export_job` (`state`,`due_at`,`id`);
--> statement-breakpoint
CREATE INDEX `export_job_company_time_idx` ON `export_job` (`organization_id`,`created_at`,`id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `export_job_scope_unique` ON `export_job` (`id`,`organization_id`);
--> statement-breakpoint
CREATE INDEX `export_row_job_cursor_idx` ON `export_row` (`job_id`,`ordinal`);
--> statement-breakpoint
CREATE UNIQUE INDEX `handoff_follow_up_command_unique` ON `handoff_follow_up_review` (`controller_id`,`command_id`);
--> statement-breakpoint
CREATE INDEX `handoff_follow_up_conversation_idx` ON `handoff_follow_up_review` (`organization_id`,`conversation_id`,`reviewed_at`,`run_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `handoff_follow_up_item_command_unique` ON `handoff_follow_up_item_event` (`controller_id`,`command_id`);
--> statement-breakpoint
CREATE INDEX `handoff_follow_up_item_run_idx` ON `handoff_follow_up_item_event` (`controller_id`,`run_id`,`item_index`,`revision`);
--> statement-breakpoint
CREATE INDEX `identity_audit_organization_time_idx` ON `identity_audit_event` (`organization_id`,`created_at`);
--> statement-breakpoint
CREATE INDEX `identity_audit_request_idx` ON `identity_audit_event` (`request_id`);
--> statement-breakpoint
CREATE INDEX `ingest_event_delivery_idx` ON `ingest_event` (`state`,`processed_at`,`delivery_due_at`,`created_at`,`id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `ingest_event_message_unique` ON `ingest_event` (`message_id`);
--> statement-breakpoint
CREATE INDEX `ingest_event_pending_idx` ON `ingest_event` (`state`,`created_at`,`id`);
--> statement-breakpoint
CREATE INDEX `invitation_email_idx` ON `invitation` (`email`);
--> statement-breakpoint
CREATE UNIQUE INDEX `invitation_flow_member_id_unique` ON `invitation_flow` (`member_id`);
--> statement-breakpoint
CREATE INDEX `invitation_organizationId_idx` ON `invitation` (`organization_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `invitation_pending_email_unique` ON `invitation` (`organization_id`,`email`) WHERE "invitation"."status" = 'pending';
--> statement-breakpoint
CREATE INDEX `knowledge_audit_organization_time_idx` ON `knowledge_audit_event` (`organization_id`,`created_at`,`id`);
--> statement-breakpoint
CREATE INDEX `knowledge_chunk_revision_idx` ON `knowledge_chunk` (`organization_id`,`document_id`,`revision`,`ordinal`);
--> statement-breakpoint
CREATE UNIQUE INDEX `knowledge_product_source_import_unique` ON `knowledge_product_source` (`organization_id`,`document_id`,`snapshot_id`);
--> statement-breakpoint
CREATE INDEX `knowledge_product_source_snapshot_idx` ON `knowledge_product_source` (`snapshot_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `member_id_organization_unique` ON `member` (`id`,`organization_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `member_organization_user_unique` ON `member` (`organization_id`,`user_id`);
--> statement-breakpoint
CREATE INDEX `member_organizationId_idx` ON `member` (`organization_id`);
--> statement-breakpoint
CREATE INDEX `member_userId_idx` ON `member` (`user_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `message_append_message_unique` ON `message_append` (`message_id`);
--> statement-breakpoint
CREATE INDEX `message_conversation_time_idx` ON `message` (`organization_id`,`conversation_id`,`event_at`,`id`);
--> statement-breakpoint
CREATE INDEX `message_org_order_idx` ON `message` (`organization_id`,`order_number`,`conversation_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `message_platform_unique` ON `message` (`store_id`,`conversation_id`,`platform_message_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `message_scope_unique` ON `message` (`id`,`organization_id`,`store_id`,`conversation_id`);
--> statement-breakpoint
CREATE INDEX `message_store_platform_idx` ON `message` (`store_id`,`platform_message_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `organization_slug_unique` ON `organization` (`slug`);
--> statement-breakpoint
CREATE INDEX ozon_push_event_due ON ozon_push_event(state,next_attempt_at,lease_until,store_id);
--> statement-breakpoint
CREATE INDEX ozon_push_event_scope ON ozon_push_event(organization_id,store_id,received_at,id);
--> statement-breakpoint
CREATE INDEX posting_cost_snapshot_posting_idx ON posting_cost_snapshot(organization_id,store_id,posting_number);
--> statement-breakpoint
CREATE INDEX posting_cost_snapshot_product_idx ON posting_cost_snapshot(organization_id,store_id,product_id,captured_at);
--> statement-breakpoint
CREATE INDEX posting_detail_due_idx ON posting(store_id,fulfillment_type,detail_epoch,detail_state,detail_due_at,posting_number);
--> statement-breakpoint
CREATE INDEX posting_number_idx ON posting(organization_id,store_id,fulfillment_type,order_number,order_id,posting_number);
--> statement-breakpoint
CREATE INDEX posting_observation_history_idx ON posting_observation(organization_id,store_id,fulfillment_type,posting_number,source,observed_at,id);
--> statement-breakpoint
CREATE INDEX posting_order_at_idx ON posting(organization_id,store_id,fulfillment_type,order_at,posting_number);
--> statement-breakpoint
CREATE INDEX posting_order_idx ON posting(organization_id,store_id,fulfillment_type,order_id);
--> statement-breakpoint
CREATE UNIQUE INDEX posting_scope_unique ON posting(store_id,organization_id,fulfillment_type,posting_number);
--> statement-breakpoint
CREATE INDEX product_alias_lookup_idx ON product_alias(organization_id,store_id,kind,alias);
--> statement-breakpoint
CREATE INDEX product_alias_product_idx ON product_alias(organization_id,store_id,product_id);
--> statement-breakpoint
CREATE INDEX product_archived_idx ON product(organization_id,store_id,archived,id);
--> statement-breakpoint
CREATE UNIQUE INDEX product_costing_open_unique ON product_costing(store_id,product_id) WHERE valid_to IS NULL;
--> statement-breakpoint
CREATE INDEX product_costing_window_idx ON product_costing(store_id,product_id,valid_from,valid_to);
--> statement-breakpoint
CREATE INDEX product_detail_due_idx ON product(store_id,detail_epoch,detail_state,detail_due_at,id);
--> statement-breakpoint
CREATE INDEX product_listed_idx ON product(organization_id,store_id,listed_at);
--> statement-breakpoint
CREATE INDEX product_model_idx ON product(store_id,model_id) WHERE model_id IS NOT NULL;
--> statement-breakpoint
CREATE INDEX product_offer_idx ON product(organization_id,store_id,offer_id);
--> statement-breakpoint
CREATE INDEX product_price_idx ON product(organization_id,store_id,CAST(price AS REAL));
--> statement-breakpoint
CREATE INDEX product_profile_attributes_due_idx
ON product_service_profile(store_id,organization_id,attributes_due_at,product_id)
WHERE attributes_state='pending';
--> statement-breakpoint
CREATE INDEX product_profile_description_due_idx
ON product_service_profile(store_id,organization_id,description_due_at,product_id)
WHERE description_state='pending';
--> statement-breakpoint
CREATE UNIQUE INDEX product_scope_unique ON product(store_id,organization_id,id);
--> statement-breakpoint
CREATE INDEX product_sku_idx ON product(organization_id,store_id,sku);
--> statement-breakpoint
CREATE INDEX product_snapshot_history_idx ON product_source_snapshot(organization_id,store_id,product_id,observed_at,id);
--> statement-breakpoint
CREATE UNIQUE INDEX product_snapshot_scope_unique ON product_source_snapshot(organization_id,store_id,product_id,id);
--> statement-breakpoint
CREATE INDEX product_sourcing_scope_idx ON product_sourcing(organization_id,store_id,product_id);
--> statement-breakpoint
CREATE INDEX product_stock_product_idx ON product_stock(organization_id,store_id,product_id);
--> statement-breakpoint
CREATE INDEX product_sync_state_due_idx ON product_sync_state(store_id,epoch,state,due_at,product_id);
--> statement-breakpoint
CREATE UNIQUE INDEX `rate_limit_key_unique` ON `rate_limit` (`key`);
