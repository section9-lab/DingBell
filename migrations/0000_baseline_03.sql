CREATE INDEX `reply_policy_audit_organization_time_idx` ON `reply_policy_audit_event` (`organization_id`,`created_at`,`id`);
--> statement-breakpoint
CREATE INDEX `reply_policy_audit_request_idx` ON `reply_policy_audit_event` (`request_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX runtime_agent_binding_kind_run_unique ON runtime_agent_binding(kind,run_id);
--> statement-breakpoint
CREATE UNIQUE INDEX runtime_agent_binding_uid_unique ON runtime_agent_binding(uid);
--> statement-breakpoint
CREATE UNIQUE INDEX `send_attempt_intent_unique` ON `send_attempt` (`controller_id`,`intent_id`);
--> statement-breakpoint
CREATE INDEX send_attempt_metrics_idx
ON send_attempt(organization_id,store_id,state,finished_at,started_at,conversation_id);
--> statement-breakpoint
CREATE INDEX `send_intent_conversation_time_idx` ON `send_intent` (`organization_id`,`conversation_id`,`created_at`,`id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `send_intent_scope_unique` ON `send_intent` (`controller_id`,`id`,`organization_id`,`store_id`,`conversation_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `session_token_unique` ON `session` (`token`);
--> statement-breakpoint
CREATE INDEX `session_userId_idx` ON `session` (`user_id`);
--> statement-breakpoint
CREATE INDEX `store_audit_organization_time_idx` ON `store_audit_event` (`organization_id`,`created_at`,`id`);
--> statement-breakpoint
CREATE INDEX `store_audit_request_idx` ON `store_audit_event` (`request_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX store_coordinator_scope_unique ON store_coordinator(store_id,organization_id);
--> statement-breakpoint
CREATE INDEX `store_grant_member_idx` ON `store_grant` (`member_id`,`organization_id`,`store_id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `store_id_organization_unique` ON `store` (`id`,`organization_id`);
--> statement-breakpoint
CREATE INDEX `store_organization_created_idx` ON `store` (`organization_id`,`created_at`,`id`);
--> statement-breakpoint
CREATE UNIQUE INDEX `store_platform_account_unique` ON `store` (`organization_id`,`platform`,`platform_store_id`);
--> statement-breakpoint
CREATE INDEX store_sync_source_due_idx ON store_sync_source(enabled,due_at,store_id);
--> statement-breakpoint
CREATE UNIQUE INDEX store_sync_source_scope_unique ON store_sync_source(store_id,organization_id,source);
--> statement-breakpoint
CREATE INDEX sync_cursor_due_idx ON sync_cursor(store_id,completed,due_at,stream,thread_id);
--> statement-breakpoint
CREATE UNIQUE INDEX `user_email_unique` ON `user` (`email`);
--> statement-breakpoint
CREATE INDEX `verification_identifier_idx` ON `verification` (`identifier`);
--> statement-breakpoint
CREATE VIEW commerce_posting AS
SELECT p.* FROM posting p WHERE NOT (p.fulfillment_type='fbs' AND EXISTS (
  SELECT 1 FROM posting q WHERE q.fulfillment_type='fbp' AND q.store_id=p.store_id AND q.organization_id=p.organization_id
    AND q.posting_number=p.posting_number AND q.order_id=p.order_id AND q.order_number=p.order_number));
--> statement-breakpoint
CREATE VIEW fbo_posting AS SELECT `posting_number`,`organization_id`,`store_id`,`order_id`,`order_number`,`list_facts`,`list_observed_at`,`detail_facts`,`detail_observed_at`,`detail_epoch`,`detail_generation`,`detail_revision`,`detail_state`,`detail_attempt`,`detail_due_at`,`detail_error` FROM posting WHERE fulfillment_type='fbo';
--> statement-breakpoint
CREATE VIEW fbo_posting_observation AS SELECT `id`,`organization_id`,`store_id`,`posting_number`,`source`,`facts`,`observed_at` FROM posting_observation WHERE fulfillment_type='fbo';
--> statement-breakpoint
CREATE VIEW fbo_sync_window AS SELECT `store_id`,`organization_id`,`epoch`,`generation`,`revision`,`history_start`,`since`,`to`,`cursor`,`recent_cursors`,`state`,`due_at`,`last_kind`,`last_completed_to` FROM posting_sync_window WHERE source='fbo_postings';
--> statement-breakpoint
CREATE VIEW fbp_posting AS SELECT `posting_number`,`organization_id`,`store_id`,`order_id`,`order_number`,`list_facts`,`list_observed_at`,`detail_facts`,`detail_observed_at`,`detail_epoch`,`detail_generation`,`detail_revision`,`detail_state`,`detail_attempt`,`detail_due_at`,`detail_error` FROM posting WHERE fulfillment_type='fbp';
--> statement-breakpoint
CREATE VIEW fbp_posting_observation AS SELECT `id`,`organization_id`,`store_id`,`posting_number`,`source`,`facts`,`observed_at` FROM posting_observation WHERE fulfillment_type='fbp';
--> statement-breakpoint
CREATE VIEW fbp_sync_window AS SELECT `store_id`,`organization_id`,`epoch`,`generation`,`revision`,`history_start`,`since`,`to`,`cursor`,`recent_cursors`,`state`,`due_at`,`last_kind`,`last_completed_to` FROM posting_sync_window WHERE source='fbp_postings';
--> statement-breakpoint
CREATE VIEW fbs_posting AS SELECT `posting_number`,`organization_id`,`store_id`,`order_id`,`order_number`,`list_facts`,`list_observed_at`,`detail_facts`,`detail_observed_at`,`detail_epoch`,`detail_generation`,`detail_revision`,`detail_state`,`detail_attempt`,`detail_due_at`,`detail_error` FROM posting WHERE fulfillment_type='fbs';
--> statement-breakpoint
CREATE VIEW fbs_posting_observation AS SELECT `id`,`organization_id`,`store_id`,`posting_number`,`source`,`facts`,`observed_at` FROM posting_observation WHERE fulfillment_type='fbs';
--> statement-breakpoint
CREATE VIEW fbs_sync_window AS SELECT `store_id`,`organization_id`,`epoch`,`generation`,`revision`,`history_start`,`since`,`to`,`cursor`,`recent_cursors`,`state`,`due_at`,`last_kind`,`last_completed_to` FROM posting_sync_window WHERE source='fbs_postings';
--> statement-breakpoint
CREATE VIEW product_sku AS SELECT organization_id,store_id,alias AS sku,product_id,source FROM product_alias WHERE kind='sku';
--> statement-breakpoint
CREATE TRIGGER accounting_basis_immutable BEFORE UPDATE ON accounting_posting_basis
BEGIN SELECT RAISE(ABORT,'ACCOUNTING_BASIS_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER accounting_rule_immutable BEFORE UPDATE ON accounting_rule
BEGIN SELECT RAISE(ABORT,'ACCOUNTING_RULE_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER ai_document_evidence_append_only BEFORE UPDATE ON ai_document_evidence
WHEN NEW.run_id IS NOT OLD.run_id OR NEW.organization_id IS NOT OLD.organization_id OR NEW.scope IS NOT OLD.scope
 OR NEW.profile IS NOT OLD.profile OR NEW.question_hash IS NOT OLD.question_hash OR NEW.created_at IS NOT OLD.created_at
 OR json_array_length(NEW.documents) < json_array_length(OLD.documents)
 OR EXISTS (SELECT 1 FROM json_each(OLD.documents) kept WHERE NOT EXISTS (
   SELECT 1 FROM json_each(NEW.documents) fresh WHERE json_extract(fresh.value,'$.documentId')=json_extract(kept.value,'$.documentId')
    AND json_extract(fresh.value,'$.revision')=json_extract(kept.value,'$.revision')
    AND json_extract(fresh.value,'$.contentHash')=json_extract(kept.value,'$.contentHash')))
BEGIN SELECT RAISE(ABORT,'AI_DOCUMENT_EVIDENCE_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER ai_document_evidence_no_delete BEFORE DELETE ON ai_document_evidence
BEGIN SELECT RAISE(ABORT,'AI_DOCUMENT_EVIDENCE_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER ai_execution_delete_guard BEFORE DELETE ON ai_execution
BEGIN SELECT RAISE(ABORT,'AI_FINANCIAL_RECORD_REQUIRED'); END;
--> statement-breakpoint
CREATE TRIGGER ai_execution_immutable BEFORE UPDATE ON ai_execution
WHEN NEW.id IS NOT OLD.id OR NEW.organization_id IS NOT OLD.organization_id OR NEW.store_id IS NOT OLD.store_id OR NEW.conversation_id IS NOT OLD.conversation_id
 OR NEW.controller_id IS NOT OLD.controller_id OR NEW.payload IS NOT OLD.payload OR NEW.payload_hash IS NOT OLD.payload_hash OR NEW.config IS NOT OLD.config
 OR NEW.per_generation_micros IS NOT OLD.per_generation_micros OR NEW.reserved_micros IS NOT OLD.reserved_micros OR NEW.max_generations IS NOT OLD.max_generations OR NEW.created_at IS NOT OLD.created_at
 OR NEW.generations<OLD.generations OR NEW.generations>OLD.generations+1 OR (OLD.closure IS NOT NULL AND NEW.generations IS NOT OLD.generations)
 OR (OLD.receipt IS NOT NULL AND NEW.receipt IS NOT OLD.receipt) OR (OLD.closure IS NOT NULL AND NEW.closure IS NOT OLD.closure)
BEGIN SELECT RAISE(ABORT,'AI_EXECUTION_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER ai_execution_insert_guard BEFORE INSERT ON ai_execution
WHEN json_extract(NEW.payload,'$.schemaVersion') IS NOT 1 OR NOT (
 (json_extract(NEW.payload,'$.run.schemaVersion') IS 1 AND json_extract(NEW.payload,'$.run.kind') IS NULL)
 OR (json_extract(NEW.payload,'$.run.schemaVersion') IS 2 AND json_extract(NEW.payload,'$.run.kind') IS 'intake'
  AND NEW.max_generations=1 AND json_extract(NEW.config,'$.model.promptVersion') IS 'intake-v1'))
 OR json_extract(NEW.payload,'$.run.request.runId') IS NOT NEW.id OR json_extract(NEW.payload,'$.run.scope.organizationId') IS NOT NEW.organization_id
 OR json_extract(NEW.payload,'$.run.scope.storeId') IS NOT NEW.store_id OR json_extract(NEW.payload,'$.run.scope.conversationId') IS NOT NEW.conversation_id
 OR json_extract(NEW.payload,'$.run.scope.controllerId') IS NOT NEW.controller_id OR json_extract(NEW.config,'$.maxGenerations') IS NOT NEW.max_generations
 OR json_extract(NEW.payload,'$.target.agent') IS NOT 'Support' OR json_extract(NEW.payload,'$.target.instanceId') IS NOT ('ai-support:'||NEW.id) OR json_extract(NEW.payload,'$.target.dispatchKey') IS NOT NEW.id
 OR NEW.generations<>0 OR NEW.receipt IS NOT NULL OR NEW.closure IS NOT NULL
BEGIN SELECT RAISE(ABORT,'AI_EXECUTION_SCOPE_MISMATCH'); END;
--> statement-breakpoint
CREATE TRIGGER ai_fact_evidence_immutable BEFORE UPDATE ON ai_fact_evidence
BEGIN SELECT RAISE(ABORT,'AI_FACT_EVIDENCE_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER ai_fact_evidence_no_delete BEFORE DELETE ON ai_fact_evidence
BEGIN SELECT RAISE(ABORT,'AI_FACT_EVIDENCE_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER ai_generation_delete_guard BEFORE DELETE ON ai_generation
BEGIN SELECT RAISE(ABORT,'AI_FINANCIAL_RECORD_REQUIRED'); END;
--> statement-breakpoint
CREATE TRIGGER ai_generation_immutable BEFORE UPDATE ON ai_generation
WHEN NEW.run_id IS NOT OLD.run_id OR NEW.sequence IS NOT OLD.sequence OR NEW.claimed_at IS NOT OLD.claimed_at
 OR (OLD.usage IS NOT NULL AND (NEW.usage IS NOT OLD.usage OR NEW.charged_micros IS NOT OLD.charged_micros OR NEW.settled_at IS NOT OLD.settled_at))
BEGIN SELECT RAISE(ABORT,'AI_GENERATION_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER ai_generation_insert_guard BEFORE INSERT ON ai_generation
WHEN NOT EXISTS (SELECT 1 FROM ai_execution r WHERE r.id=NEW.run_id AND r.generations=NEW.sequence AND r.closure IS NULL AND NEW.claimed_at>=r.created_at)
BEGIN SELECT RAISE(ABORT,'AI_GENERATION_UNAUTHORIZED'); END;
--> statement-breakpoint
CREATE TRIGGER company_ai_model_revision_immutable BEFORE UPDATE ON company_ai_model_revision BEGIN
  SELECT RAISE(ABORT,'COMPANY_AI_MODEL_IMMUTABLE');
END;
--> statement-breakpoint
CREATE TRIGGER conversation_control_event_immutable BEFORE UPDATE ON conversation_control_event
BEGIN SELECT RAISE(ABORT,'CONTROL_EVENT_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER conversation_control_event_insert_guard BEFORE INSERT ON conversation_control_event
BEGIN
  SELECT (CASE WHEN NOT EXISTS (SELECT 1 FROM conversation_control
    WHERE controller_id=NEW.controller_id AND organization_id=NEW.organization_id AND store_id=NEW.store_id AND conversation_id=NEW.conversation_id)
    THEN RAISE(ABORT,'CONTROL_SCOPE_MISMATCH') END);
  SELECT (CASE WHEN EXISTS (SELECT 1 FROM conversation_control_event
    WHERE controller_id=NEW.controller_id AND (sequence=NEW.sequence OR command_id=NEW.command_id)
      AND receipt<>NEW.receipt)
    THEN RAISE(ABORT,'CONTROL_EVENT_CONFLICT') END);
END;
--> statement-breakpoint
CREATE TRIGGER conversation_control_scope_immutable BEFORE UPDATE ON conversation_control
WHEN NEW.controller_id<>OLD.controller_id OR NEW.organization_id<>OLD.organization_id
  OR NEW.store_id<>OLD.store_id OR NEW.conversation_id<>OLD.conversation_id
BEGIN SELECT RAISE(ABORT,'CONTROL_SCOPE_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER conversation_control_state_monotonic BEFORE UPDATE ON conversation_control
WHEN NEW.sequence<OLD.sequence OR NEW.version<OLD.version OR NEW.control_epoch<OLD.control_epoch
BEGIN SELECT RAISE(ABORT,'CONTROL_STATE_REGRESSION'); END;
--> statement-breakpoint
CREATE TRIGGER conversation_message_sequence_insert BEFORE INSERT ON conversation
WHEN typeof(NEW.message_sequence)<>'integer' OR NEW.message_sequence<>0
BEGIN SELECT RAISE(ABORT,'MESSAGE_SEQUENCE_INVALID'); END;
--> statement-breakpoint
CREATE TRIGGER conversation_message_sequence_update BEFORE UPDATE OF message_sequence ON conversation
WHEN typeof(OLD.message_sequence)<>'integer' OR typeof(NEW.message_sequence)<>'integer'
  OR OLD.message_sequence NOT BETWEEN 0 AND 9007199254740991 OR NEW.message_sequence NOT BETWEEN 0 AND 9007199254740991
  OR (NEW.message_sequence<>OLD.message_sequence AND NEW.message_sequence<>OLD.message_sequence+1)
BEGIN SELECT RAISE(ABORT,'MESSAGE_SEQUENCE_INVALID'); END;
--> statement-breakpoint
CREATE TRIGGER fbo_observation_compat_delete INSTEAD OF DELETE ON fbo_posting_observation
BEGIN
  DELETE FROM posting_observation WHERE `fulfillment_type`='fbo' AND `id`=OLD.`id`;
END;
--> statement-breakpoint
CREATE TRIGGER fbo_observation_compat_insert INSTEAD OF INSERT ON fbo_posting_observation
BEGIN
  INSERT OR IGNORE INTO posting_observation(`fulfillment_type`,`id`,`organization_id`,`store_id`,`posting_number`,`source`,`facts`,`observed_at`) VALUES('fbo',NEW.`id`,NEW.`organization_id`,NEW.`store_id`,NEW.`posting_number`,NEW.`source`,NEW.`facts`,NEW.`observed_at`);
END;
--> statement-breakpoint
CREATE TRIGGER fbo_observation_compat_update INSTEAD OF UPDATE ON fbo_posting_observation
BEGIN
  UPDATE posting_observation SET `id`=NEW.`id`,`organization_id`=NEW.`organization_id`,`store_id`=NEW.`store_id`,`posting_number`=NEW.`posting_number`,`source`=NEW.`source`,`facts`=NEW.`facts`,`observed_at`=NEW.`observed_at` WHERE `fulfillment_type`='fbo' AND `id`=OLD.`id`;
END;
--> statement-breakpoint
CREATE TRIGGER fbo_posting_compat_delete INSTEAD OF DELETE ON fbo_posting
BEGIN
  DELETE FROM posting WHERE `fulfillment_type`='fbo' AND `store_id`=OLD.`store_id` AND `posting_number`=OLD.`posting_number`;
END;
--> statement-breakpoint
CREATE TRIGGER fbo_posting_compat_insert INSTEAD OF INSERT ON fbo_posting
BEGIN
  INSERT OR IGNORE INTO posting(`fulfillment_type`,`posting_number`,`organization_id`,`store_id`,`order_id`,`order_number`,`list_facts`,`list_observed_at`,`detail_facts`,`detail_observed_at`,`detail_epoch`,`detail_generation`,`detail_revision`,`detail_state`,`detail_attempt`,`detail_due_at`,`detail_error`,`order_at`,`order_time_source`)
  VALUES('fbo',NEW.`posting_number`,NEW.`organization_id`,NEW.`store_id`,NEW.`order_id`,NEW.`order_number`,NEW.`list_facts`,NEW.`list_observed_at`,NEW.`detail_facts`,NEW.`detail_observed_at`,NEW.`detail_epoch`,NEW.`detail_generation`,COALESCE(NEW.`detail_revision`,0),COALESCE(NEW.`detail_state`,'pending'),COALESCE(NEW.`detail_attempt`,0),NEW.`detail_due_at`,NEW.`detail_error`,CAST(ROUND((julianday(COALESCE(json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.orderDate'),
    CASE WHEN 'fbo'='fbo' THEN json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.createdAt') END,
    json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.inProcessAt')))-2440587.5)*86400000) AS INTEGER),CASE
    WHEN json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.orderDate') IS NOT NULL THEN 'order_date'
    WHEN 'fbo'='fbo' AND json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.createdAt') IS NOT NULL THEN 'created_at'
    WHEN json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.inProcessAt') IS NOT NULL THEN 'in_process_at'
    ELSE NULL END);
END;
--> statement-breakpoint
CREATE TRIGGER fbo_posting_compat_update INSTEAD OF UPDATE ON fbo_posting
BEGIN
  UPDATE posting SET `posting_number`=NEW.`posting_number`,`organization_id`=NEW.`organization_id`,`store_id`=NEW.`store_id`,`order_id`=NEW.`order_id`,`order_number`=NEW.`order_number`,`list_facts`=NEW.`list_facts`,`list_observed_at`=NEW.`list_observed_at`,`detail_facts`=NEW.`detail_facts`,`detail_observed_at`=NEW.`detail_observed_at`,`detail_epoch`=NEW.`detail_epoch`,`detail_generation`=NEW.`detail_generation`,`detail_revision`=NEW.`detail_revision`,`detail_state`=NEW.`detail_state`,`detail_attempt`=NEW.`detail_attempt`,`detail_due_at`=NEW.`detail_due_at`,`detail_error`=NEW.`detail_error` WHERE `fulfillment_type`='fbo' AND `store_id`=OLD.`store_id` AND `posting_number`=OLD.`posting_number`;
END;
--> statement-breakpoint
CREATE TRIGGER fbo_window_compat_delete INSTEAD OF DELETE ON fbo_sync_window
BEGIN
  DELETE FROM posting_sync_window WHERE `source`='fbo_postings' AND `store_id`=OLD.`store_id`;
END;
--> statement-breakpoint
CREATE TRIGGER fbo_window_compat_insert INSTEAD OF INSERT ON fbo_sync_window
BEGIN
  INSERT OR IGNORE INTO posting_sync_window(`source`,`store_id`,`organization_id`,`epoch`,`generation`,`revision`,`history_start`,`since`,`to`,`cursor`,`recent_cursors`,`state`,`due_at`,`last_kind`,`last_completed_to`) VALUES('fbo_postings',NEW.`store_id`,NEW.`organization_id`,NEW.`epoch`,COALESCE(NEW.`generation`,1),COALESCE(NEW.`revision`,0),NEW.`history_start`,NEW.`since`,NEW.`to`,NEW.`cursor`,COALESCE(NEW.`recent_cursors`,'[]'),COALESCE(NEW.`state`,'active'),NEW.`due_at`,COALESCE(NEW.`last_kind`,'details'),NEW.`last_completed_to`);
END;
--> statement-breakpoint
CREATE TRIGGER fbo_window_compat_update INSTEAD OF UPDATE ON fbo_sync_window
BEGIN
  UPDATE posting_sync_window SET `store_id`=NEW.`store_id`,`organization_id`=NEW.`organization_id`,`epoch`=NEW.`epoch`,`generation`=NEW.`generation`,`revision`=NEW.`revision`,`history_start`=NEW.`history_start`,`since`=NEW.`since`,`to`=NEW.`to`,`cursor`=NEW.`cursor`,`recent_cursors`=NEW.`recent_cursors`,`state`=NEW.`state`,`due_at`=NEW.`due_at`,`last_kind`=NEW.`last_kind`,`last_completed_to`=NEW.`last_completed_to` WHERE `source`='fbo_postings' AND `store_id`=OLD.`store_id`;
END;
--> statement-breakpoint
CREATE TRIGGER fbp_observation_compat_delete INSTEAD OF DELETE ON fbp_posting_observation
BEGIN
  DELETE FROM posting_observation WHERE `fulfillment_type`='fbp' AND `id`=OLD.`id`;
END;
--> statement-breakpoint
CREATE TRIGGER fbp_observation_compat_insert INSTEAD OF INSERT ON fbp_posting_observation
BEGIN
  INSERT OR IGNORE INTO posting_observation(`fulfillment_type`,`id`,`organization_id`,`store_id`,`posting_number`,`source`,`facts`,`observed_at`) VALUES('fbp',NEW.`id`,NEW.`organization_id`,NEW.`store_id`,NEW.`posting_number`,NEW.`source`,NEW.`facts`,NEW.`observed_at`);
END;
--> statement-breakpoint
CREATE TRIGGER fbp_observation_compat_update INSTEAD OF UPDATE ON fbp_posting_observation
BEGIN
  UPDATE posting_observation SET `id`=NEW.`id`,`organization_id`=NEW.`organization_id`,`store_id`=NEW.`store_id`,`posting_number`=NEW.`posting_number`,`source`=NEW.`source`,`facts`=NEW.`facts`,`observed_at`=NEW.`observed_at` WHERE `fulfillment_type`='fbp' AND `id`=OLD.`id`;
END;
--> statement-breakpoint
CREATE TRIGGER fbp_posting_compat_delete INSTEAD OF DELETE ON fbp_posting
BEGIN
  DELETE FROM posting WHERE `fulfillment_type`='fbp' AND `store_id`=OLD.`store_id` AND `posting_number`=OLD.`posting_number`;
END;
--> statement-breakpoint
CREATE TRIGGER fbp_posting_compat_insert INSTEAD OF INSERT ON fbp_posting
BEGIN
  INSERT OR IGNORE INTO posting(`fulfillment_type`,`posting_number`,`organization_id`,`store_id`,`order_id`,`order_number`,`list_facts`,`list_observed_at`,`detail_facts`,`detail_observed_at`,`detail_epoch`,`detail_generation`,`detail_revision`,`detail_state`,`detail_attempt`,`detail_due_at`,`detail_error`,`order_at`,`order_time_source`)
  VALUES('fbp',NEW.`posting_number`,NEW.`organization_id`,NEW.`store_id`,NEW.`order_id`,NEW.`order_number`,NEW.`list_facts`,NEW.`list_observed_at`,NEW.`detail_facts`,NEW.`detail_observed_at`,NEW.`detail_epoch`,NEW.`detail_generation`,COALESCE(NEW.`detail_revision`,0),COALESCE(NEW.`detail_state`,'pending'),COALESCE(NEW.`detail_attempt`,0),NEW.`detail_due_at`,NEW.`detail_error`,CAST(ROUND((julianday(COALESCE(json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.orderDate'),
    CASE WHEN 'fbp'='fbo' THEN json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.createdAt') END,
    json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.inProcessAt')))-2440587.5)*86400000) AS INTEGER),CASE
    WHEN json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.orderDate') IS NOT NULL THEN 'order_date'
    WHEN 'fbp'='fbo' AND json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.createdAt') IS NOT NULL THEN 'created_at'
    WHEN json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.inProcessAt') IS NOT NULL THEN 'in_process_at'
    ELSE NULL END);
END;
--> statement-breakpoint
CREATE TRIGGER fbp_posting_compat_update INSTEAD OF UPDATE ON fbp_posting
BEGIN
  UPDATE posting SET `posting_number`=NEW.`posting_number`,`organization_id`=NEW.`organization_id`,`store_id`=NEW.`store_id`,`order_id`=NEW.`order_id`,`order_number`=NEW.`order_number`,`list_facts`=NEW.`list_facts`,`list_observed_at`=NEW.`list_observed_at`,`detail_facts`=NEW.`detail_facts`,`detail_observed_at`=NEW.`detail_observed_at`,`detail_epoch`=NEW.`detail_epoch`,`detail_generation`=NEW.`detail_generation`,`detail_revision`=NEW.`detail_revision`,`detail_state`=NEW.`detail_state`,`detail_attempt`=NEW.`detail_attempt`,`detail_due_at`=NEW.`detail_due_at`,`detail_error`=NEW.`detail_error` WHERE `fulfillment_type`='fbp' AND `store_id`=OLD.`store_id` AND `posting_number`=OLD.`posting_number`;
END;
--> statement-breakpoint
CREATE TRIGGER fbp_window_compat_delete INSTEAD OF DELETE ON fbp_sync_window
BEGIN
  DELETE FROM posting_sync_window WHERE `source`='fbp_postings' AND `store_id`=OLD.`store_id`;
END;
--> statement-breakpoint
CREATE TRIGGER fbp_window_compat_insert INSTEAD OF INSERT ON fbp_sync_window
BEGIN
  INSERT OR IGNORE INTO posting_sync_window(`source`,`store_id`,`organization_id`,`epoch`,`generation`,`revision`,`history_start`,`since`,`to`,`cursor`,`recent_cursors`,`state`,`due_at`,`last_kind`,`last_completed_to`) VALUES('fbp_postings',NEW.`store_id`,NEW.`organization_id`,NEW.`epoch`,COALESCE(NEW.`generation`,1),COALESCE(NEW.`revision`,0),NEW.`history_start`,NEW.`since`,NEW.`to`,NEW.`cursor`,COALESCE(NEW.`recent_cursors`,'[]'),COALESCE(NEW.`state`,'active'),NEW.`due_at`,COALESCE(NEW.`last_kind`,'details'),NEW.`last_completed_to`);
END;
--> statement-breakpoint
CREATE TRIGGER fbp_window_compat_update INSTEAD OF UPDATE ON fbp_sync_window
BEGIN
  UPDATE posting_sync_window SET `store_id`=NEW.`store_id`,`organization_id`=NEW.`organization_id`,`epoch`=NEW.`epoch`,`generation`=NEW.`generation`,`revision`=NEW.`revision`,`history_start`=NEW.`history_start`,`since`=NEW.`since`,`to`=NEW.`to`,`cursor`=NEW.`cursor`,`recent_cursors`=NEW.`recent_cursors`,`state`=NEW.`state`,`due_at`=NEW.`due_at`,`last_kind`=NEW.`last_kind`,`last_completed_to`=NEW.`last_completed_to` WHERE `source`='fbp_postings' AND `store_id`=OLD.`store_id`;
END;
--> statement-breakpoint
CREATE TRIGGER fbs_observation_compat_delete INSTEAD OF DELETE ON fbs_posting_observation
BEGIN
  DELETE FROM posting_observation WHERE `fulfillment_type`='fbs' AND `id`=OLD.`id`;
END;
--> statement-breakpoint
CREATE TRIGGER fbs_observation_compat_insert INSTEAD OF INSERT ON fbs_posting_observation
BEGIN
  INSERT OR IGNORE INTO posting_observation(`fulfillment_type`,`id`,`organization_id`,`store_id`,`posting_number`,`source`,`facts`,`observed_at`) VALUES('fbs',NEW.`id`,NEW.`organization_id`,NEW.`store_id`,NEW.`posting_number`,NEW.`source`,NEW.`facts`,NEW.`observed_at`);
END;
--> statement-breakpoint
CREATE TRIGGER fbs_observation_compat_update INSTEAD OF UPDATE ON fbs_posting_observation
BEGIN
  UPDATE posting_observation SET `id`=NEW.`id`,`organization_id`=NEW.`organization_id`,`store_id`=NEW.`store_id`,`posting_number`=NEW.`posting_number`,`source`=NEW.`source`,`facts`=NEW.`facts`,`observed_at`=NEW.`observed_at` WHERE `fulfillment_type`='fbs' AND `id`=OLD.`id`;
END;
--> statement-breakpoint
CREATE TRIGGER fbs_posting_compat_delete INSTEAD OF DELETE ON fbs_posting
BEGIN
  DELETE FROM posting WHERE `fulfillment_type`='fbs' AND `store_id`=OLD.`store_id` AND `posting_number`=OLD.`posting_number`;
END;
--> statement-breakpoint
CREATE TRIGGER fbs_posting_compat_insert INSTEAD OF INSERT ON fbs_posting
BEGIN
  INSERT OR IGNORE INTO posting(`fulfillment_type`,`posting_number`,`organization_id`,`store_id`,`order_id`,`order_number`,`list_facts`,`list_observed_at`,`detail_facts`,`detail_observed_at`,`detail_epoch`,`detail_generation`,`detail_revision`,`detail_state`,`detail_attempt`,`detail_due_at`,`detail_error`,`order_at`,`order_time_source`)
  VALUES('fbs',NEW.`posting_number`,NEW.`organization_id`,NEW.`store_id`,NEW.`order_id`,NEW.`order_number`,NEW.`list_facts`,NEW.`list_observed_at`,NEW.`detail_facts`,NEW.`detail_observed_at`,NEW.`detail_epoch`,NEW.`detail_generation`,COALESCE(NEW.`detail_revision`,0),COALESCE(NEW.`detail_state`,'pending'),COALESCE(NEW.`detail_attempt`,0),NEW.`detail_due_at`,NEW.`detail_error`,CAST(ROUND((julianday(COALESCE(json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.orderDate'),
    CASE WHEN 'fbs'='fbo' THEN json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.createdAt') END,
    json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.inProcessAt')))-2440587.5)*86400000) AS INTEGER),CASE
    WHEN json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.orderDate') IS NOT NULL THEN 'order_date'
    WHEN 'fbs'='fbo' AND json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.createdAt') IS NOT NULL THEN 'created_at'
    WHEN json_extract((CASE WHEN NEW.detail_facts IS NOT NULL AND (NEW.list_facts IS NULL OR NEW.detail_observed_at>=NEW.list_observed_at) THEN NEW.detail_facts ELSE NEW.list_facts END),'$.inProcessAt') IS NOT NULL THEN 'in_process_at'
    ELSE NULL END);
END;
--> statement-breakpoint
CREATE TRIGGER fbs_posting_compat_update INSTEAD OF UPDATE ON fbs_posting
BEGIN
  UPDATE posting SET `posting_number`=NEW.`posting_number`,`organization_id`=NEW.`organization_id`,`store_id`=NEW.`store_id`,`order_id`=NEW.`order_id`,`order_number`=NEW.`order_number`,`list_facts`=NEW.`list_facts`,`list_observed_at`=NEW.`list_observed_at`,`detail_facts`=NEW.`detail_facts`,`detail_observed_at`=NEW.`detail_observed_at`,`detail_epoch`=NEW.`detail_epoch`,`detail_generation`=NEW.`detail_generation`,`detail_revision`=NEW.`detail_revision`,`detail_state`=NEW.`detail_state`,`detail_attempt`=NEW.`detail_attempt`,`detail_due_at`=NEW.`detail_due_at`,`detail_error`=NEW.`detail_error` WHERE `fulfillment_type`='fbs' AND `store_id`=OLD.`store_id` AND `posting_number`=OLD.`posting_number`;
END;
--> statement-breakpoint
CREATE TRIGGER fbs_window_compat_delete INSTEAD OF DELETE ON fbs_sync_window
BEGIN
  DELETE FROM posting_sync_window WHERE `source`='fbs_postings' AND `store_id`=OLD.`store_id`;
END;
--> statement-breakpoint
CREATE TRIGGER fbs_window_compat_insert INSTEAD OF INSERT ON fbs_sync_window
BEGIN
  INSERT OR IGNORE INTO posting_sync_window(`source`,`store_id`,`organization_id`,`epoch`,`generation`,`revision`,`history_start`,`since`,`to`,`cursor`,`recent_cursors`,`state`,`due_at`,`last_kind`,`last_completed_to`) VALUES('fbs_postings',NEW.`store_id`,NEW.`organization_id`,NEW.`epoch`,COALESCE(NEW.`generation`,1),COALESCE(NEW.`revision`,0),NEW.`history_start`,NEW.`since`,NEW.`to`,NEW.`cursor`,COALESCE(NEW.`recent_cursors`,'[]'),COALESCE(NEW.`state`,'active'),NEW.`due_at`,COALESCE(NEW.`last_kind`,'details'),NEW.`last_completed_to`);
END;
--> statement-breakpoint
CREATE TRIGGER fbs_window_compat_update INSTEAD OF UPDATE ON fbs_sync_window
BEGIN
  UPDATE posting_sync_window SET `store_id`=NEW.`store_id`,`organization_id`=NEW.`organization_id`,`epoch`=NEW.`epoch`,`generation`=NEW.`generation`,`revision`=NEW.`revision`,`history_start`=NEW.`history_start`,`since`=NEW.`since`,`to`=NEW.`to`,`cursor`=NEW.`cursor`,`recent_cursors`=NEW.`recent_cursors`,`state`=NEW.`state`,`due_at`=NEW.`due_at`,`last_kind`=NEW.`last_kind`,`last_completed_to`=NEW.`last_completed_to` WHERE `source`='fbs_postings' AND `store_id`=OLD.`store_id`;
END;
--> statement-breakpoint
CREATE TRIGGER handoff_follow_up_item_guard BEFORE INSERT ON handoff_follow_up_item_event
BEGIN
 SELECT (CASE WHEN NOT EXISTS (
  SELECT 1 FROM conversation_control_event AS source
  JOIN conversation_control AS control ON control.controller_id=source.controller_id AND control.organization_id=source.organization_id AND control.store_id=source.store_id AND control.conversation_id=source.conversation_id
  JOIN member AS actor ON actor.id=NEW.actor_member_id AND actor.organization_id=source.organization_id AND actor.user_id=NEW.actor_user_id
  JOIN user AS person ON person.id=actor.user_id AND person.email_verified=1 AND person.name=NEW.actor_name
  WHERE source.controller_id=NEW.controller_id AND source.organization_id=NEW.organization_id AND source.store_id=NEW.store_id AND source.conversation_id=NEW.conversation_id
   AND source.sequence=NEW.source_sequence AND source.action='request_handoff' AND json_extract(source.receipt,'$.run.request.runId')=NEW.run_id AND json_extract(source.receipt,'$.input.schemaVersion')=2
   AND NEW.item_index<json_array_length(source.receipt,'$.input.neededInformation') AND control.lifecycle='open' AND control.reception<>'ai'
   AND NEW.revision=COALESCE((SELECT MAX(previous.revision)+1 FROM handoff_follow_up_item_event AS previous WHERE previous.controller_id=NEW.controller_id AND previous.run_id=NEW.run_id AND previous.item_index=NEW.item_index),1)
   AND (actor.role IN ('owner','admin') OR (actor.role='member' AND EXISTS (SELECT 1 FROM store_grant AS permission WHERE permission.organization_id=source.organization_id AND permission.store_id=source.store_id AND permission.member_id=actor.id)))
   AND NOT EXISTS (SELECT 1 FROM conversation_control_event AS newer WHERE newer.controller_id=source.controller_id AND newer.sequence>source.sequence AND newer.action IN ('ai_start','ai_resume','ai_listen','ai_intake_start'))
   AND (NEW.status<>'evidence_linked' OR EXISTS (SELECT 1 FROM message AS evidence JOIN message_append AS appended ON appended.message_id=evidence.id AND appended.organization_id=evidence.organization_id AND appended.store_id=evidence.store_id AND appended.conversation_id=evidence.conversation_id
    WHERE evidence.id=NEW.evidence_message_id AND evidence.organization_id=source.organization_id AND evidence.store_id=source.store_id AND evidence.conversation_id=source.conversation_id
     AND evidence.direction='inbound' AND evidence.sender_type='Customer' AND appended.sequence>json_extract(source.receipt,'$.run.admission.inputRevision')))
 ) THEN RAISE(ABORT,'INVALID_HANDOFF_ITEM_EVENT') END);
END;
--> statement-breakpoint
CREATE TRIGGER handoff_follow_up_item_immutable BEFORE UPDATE ON handoff_follow_up_item_event
BEGIN SELECT RAISE(ABORT,'HANDOFF_ITEM_EVENT_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER handoff_follow_up_review_guard BEFORE INSERT ON handoff_follow_up_review
BEGIN
 SELECT (CASE WHEN NOT EXISTS (
  SELECT 1 FROM conversation_control_event AS source
  JOIN conversation_control AS control ON control.controller_id=source.controller_id AND control.organization_id=source.organization_id AND control.store_id=source.store_id AND control.conversation_id=source.conversation_id
  JOIN member AS reviewer ON reviewer.id=NEW.reviewer_member_id AND reviewer.organization_id=source.organization_id AND reviewer.user_id=NEW.reviewer_user_id
  JOIN user AS person ON person.id=reviewer.user_id AND person.email_verified=1 AND person.name=NEW.reviewer_name
  WHERE source.controller_id=NEW.controller_id AND source.organization_id=NEW.organization_id AND source.store_id=NEW.store_id AND source.conversation_id=NEW.conversation_id
   AND source.sequence=NEW.source_sequence AND source.action='request_handoff' AND json_extract(source.receipt,'$.run.request.runId')=NEW.run_id
   AND control.lifecycle='open' AND control.reception<>'ai'
   AND (reviewer.role IN ('owner','admin') OR (reviewer.role='member' AND EXISTS (SELECT 1 FROM store_grant AS permission WHERE permission.organization_id=source.organization_id AND permission.store_id=source.store_id AND permission.member_id=reviewer.id)))
   AND NOT EXISTS (SELECT 1 FROM conversation_control_event AS newer WHERE newer.controller_id=source.controller_id AND newer.sequence>source.sequence AND newer.action IN ('ai_start','ai_resume','ai_listen','ai_intake_start'))
 ) THEN RAISE(ABORT,'INVALID_HANDOFF_REVIEW') END);
END;
--> statement-breakpoint
CREATE TRIGGER handoff_follow_up_review_immutable BEFORE UPDATE ON handoff_follow_up_review
BEGIN SELECT RAISE(ABORT,'HANDOFF_REVIEW_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER imported_product_snapshot_immutable_replace BEFORE INSERT ON product_source_snapshot
WHEN EXISTS (SELECT 1 FROM knowledge_product_source WHERE snapshot_id=NEW.id)
BEGIN SELECT RAISE(ABORT,'imported product snapshot is immutable'); END;
--> statement-breakpoint
CREATE TRIGGER imported_product_snapshot_immutable_update BEFORE UPDATE ON product_source_snapshot
WHEN EXISTS (SELECT 1 FROM knowledge_product_source WHERE snapshot_id=OLD.id)
BEGIN SELECT RAISE(ABORT,'imported product snapshot is immutable'); END;
--> statement-breakpoint
CREATE TRIGGER invitation_completed_is_terminal BEFORE UPDATE OF status ON invitation
WHEN NEW.status <> 'accepted' AND EXISTS (
  SELECT 1 FROM invitation_flow WHERE invitation_id = OLD.id AND completed_at IS NOT NULL
)
BEGIN
  SELECT RAISE(ABORT, 'invitation_already_completed');
END;
--> statement-breakpoint
CREATE TRIGGER invitation_member_completed AFTER INSERT ON member
WHEN EXISTS (SELECT 1 FROM invitation_flow WHERE member_id = NEW.id)
BEGIN
  UPDATE invitation_flow
    SET completed_at = CAST(unixepoch('subsecond') * 1000 AS INTEGER)
    WHERE member_id = NEW.id;
END;
--> statement-breakpoint
CREATE TRIGGER invitation_member_guard BEFORE INSERT ON member
WHEN EXISTS (SELECT 1 FROM invitation_flow WHERE member_id = NEW.id)
BEGIN
  SELECT (CASE WHEN NOT EXISTS (
    SELECT 1 FROM invitation_flow AS flow
    JOIN invitation AS invite ON invite.id = flow.invitation_id
    JOIN user AS recipient ON recipient.id = NEW.user_id
    WHERE flow.member_id = NEW.id
      AND flow.accepting_user_id = NEW.user_id
      AND flow.organization_id = NEW.organization_id
      AND flow.completed_at IS NULL
      AND invite.organization_id = NEW.organization_id
      AND invite.status = 'accepted'
      AND invite.role = NEW.role
      AND invite.role IN ('member', 'admin')
      AND invite.expires_at > CAST(unixepoch('subsecond') * 1000 AS INTEGER)
      AND lower(invite.email) = lower(recipient.email)
      AND recipient.email_verified = 1
  ) THEN RAISE(ABORT, 'invitation_membership_not_authorized') END);
END;
--> statement-breakpoint
CREATE TRIGGER knowledge_chunk_immutable BEFORE UPDATE ON knowledge_chunk
BEGIN SELECT RAISE(ABORT,'knowledge chunks are immutable'); END;
--> statement-breakpoint
CREATE TRIGGER knowledge_chunk_no_delete BEFORE DELETE ON knowledge_chunk WHEN EXISTS (
  SELECT 1 FROM knowledge_revision WHERE organization_id=OLD.organization_id AND document_id=OLD.document_id AND revision=OLD.revision)
BEGIN SELECT RAISE(ABORT,'knowledge chunks are retained'); END;
--> statement-breakpoint
CREATE TRIGGER knowledge_chunk_no_replace BEFORE INSERT ON knowledge_chunk WHEN EXISTS (
  SELECT 1 FROM knowledge_chunk WHERE organization_id=NEW.organization_id AND id=NEW.id)
BEGIN SELECT RAISE(ABORT,'knowledge chunks are immutable'); END;
--> statement-breakpoint
CREATE TRIGGER knowledge_document_scope_immutable BEFORE UPDATE OF organization_id,id,kind,store_id,product_ref,language ON knowledge_document
WHEN NEW.organization_id IS NOT OLD.organization_id OR NEW.id IS NOT OLD.id OR NEW.kind IS NOT OLD.kind
  OR NEW.store_id IS NOT OLD.store_id OR NEW.product_ref IS NOT OLD.product_ref OR NEW.language IS NOT OLD.language
BEGIN SELECT RAISE(ABORT,'knowledge scope is immutable'); END;
--> statement-breakpoint
CREATE TRIGGER knowledge_product_source_immutable_delete BEFORE DELETE ON knowledge_product_source
WHEN EXISTS (SELECT 1 FROM knowledge_document doc JOIN store ON store.id=doc.store_id AND store.organization_id=doc.organization_id
  WHERE doc.organization_id=OLD.organization_id AND doc.id=OLD.document_id)
BEGIN SELECT RAISE(ABORT,'knowledge product source is immutable'); END;
--> statement-breakpoint
CREATE TRIGGER knowledge_product_source_immutable_replace BEFORE INSERT ON knowledge_product_source
WHEN EXISTS (SELECT 1 FROM knowledge_product_source WHERE organization_id=NEW.organization_id AND document_id=NEW.document_id
  AND (revision=NEW.revision OR snapshot_id=NEW.snapshot_id))
BEGIN SELECT RAISE(ABORT,'knowledge product source is immutable'); END;
--> statement-breakpoint
CREATE TRIGGER knowledge_product_source_immutable_update BEFORE UPDATE ON knowledge_product_source
BEGIN SELECT RAISE(ABORT,'knowledge product source is immutable'); END;
--> statement-breakpoint
CREATE TRIGGER knowledge_product_source_scope BEFORE INSERT ON knowledge_product_source
WHEN NOT EXISTS (SELECT 1 FROM knowledge_document WHERE organization_id=NEW.organization_id AND id=NEW.document_id
  AND kind='product' AND store_id=NEW.store_id AND product_ref=NEW.product_id)
BEGIN SELECT RAISE(ABORT,'knowledge product source scope mismatch'); END;
--> statement-breakpoint
CREATE TRIGGER knowledge_publish_guard BEFORE UPDATE OF active_revision ON knowledge_document
WHEN NEW.active_revision IS NOT NULL AND (NEW.version<>OLD.version+1 OR NEW.active_revision<>NEW.draft_revision OR NOT EXISTS (
  SELECT 1 FROM knowledge_revision rev WHERE rev.organization_id=NEW.organization_id AND rev.document_id=NEW.id AND rev.revision=NEW.active_revision
  AND ((rev.status='ready' AND rev.tested_at IS NOT NULL AND rev.index_profile IS NOT NULL AND rev.mutation_id IS NOT NULL
    AND rev.published_at>=rev.tested_at AND length(rev.published_mutation_id)>0 AND rev.published_profile=rev.index_profile)
   OR (rev.published_profile='text-grep-2400-v1' AND rev.published_at IS NOT NULL AND length(rev.published_mutation_id)>0))))
BEGIN SELECT RAISE(ABORT,'knowledge publication requires a verified revision'); END;
--> statement-breakpoint
CREATE TRIGGER knowledge_revision_immutable BEFORE UPDATE OF organization_id,document_id,revision,title,source_json,content_hash,created_at,created_by,rollback_of ON knowledge_revision
BEGIN SELECT RAISE(ABORT,'knowledge content is immutable'); END;
--> statement-breakpoint
CREATE TRIGGER knowledge_revision_no_delete BEFORE DELETE ON knowledge_revision WHEN EXISTS (
  SELECT 1 FROM knowledge_document WHERE organization_id=OLD.organization_id AND id=OLD.document_id)
BEGIN SELECT RAISE(ABORT,'knowledge history is retained'); END;
--> statement-breakpoint
CREATE TRIGGER knowledge_revision_no_replace BEFORE INSERT ON knowledge_revision WHEN EXISTS (
  SELECT 1 FROM knowledge_revision WHERE organization_id=NEW.organization_id AND document_id=NEW.document_id AND revision=NEW.revision)
BEGIN SELECT RAISE(ABORT,'knowledge content is immutable'); END;
--> statement-breakpoint
CREATE TRIGGER knowledge_text_search_delete AFTER DELETE ON knowledge_chunk
BEGIN
  DELETE FROM knowledge_text_search WHERE organization_id=OLD.organization_id AND chunk_id=OLD.id;
END;
--> statement-breakpoint
CREATE TRIGGER knowledge_text_search_insert AFTER INSERT ON knowledge_chunk
BEGIN
  INSERT INTO knowledge_text_search(organization_id,document_id,revision,chunk_id,title,body)
    SELECT NEW.organization_id,NEW.document_id,NEW.revision,NEW.id,revision.title,NEW.body
    FROM knowledge_revision revision WHERE revision.organization_id=NEW.organization_id
      AND revision.document_id=NEW.document_id AND revision.revision=NEW.revision;
END;
--> statement-breakpoint
CREATE TRIGGER member_last_owner_delete
BEFORE DELETE ON member
WHEN instr(',' || replace(OLD.role, ' ', '') || ',', ',owner,') > 0
  AND NOT EXISTS (
    SELECT 1 FROM member
    WHERE organization_id = OLD.organization_id AND id <> OLD.id
      AND instr(',' || replace(role, ' ', '') || ',', ',owner,') > 0
  )
BEGIN
  SELECT RAISE(ABORT, 'last_owner_required');
END;
