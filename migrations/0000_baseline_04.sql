CREATE TRIGGER member_last_owner_update
BEFORE UPDATE OF role, organization_id, user_id ON member
WHEN instr(',' || replace(OLD.role, ' ', '') || ',', ',owner,') > 0
  AND (instr(',' || replace(NEW.role, ' ', '') || ',', ',owner,') = 0
    OR NEW.organization_id <> OLD.organization_id OR NEW.user_id <> OLD.user_id)
  AND NOT EXISTS (
    SELECT 1 FROM member
    WHERE organization_id = OLD.organization_id AND id <> OLD.id
      AND instr(',' || replace(role, ' ', '') || ',', ',owner,') > 0
  )
BEGIN
  SELECT RAISE(ABORT, 'last_owner_required');
END;
--> statement-breakpoint
CREATE TRIGGER message_append_after_insert AFTER INSERT ON message
BEGIN
  UPDATE conversation SET message_sequence=message_sequence+1 WHERE id=NEW.conversation_id
    AND organization_id=NEW.organization_id AND store_id=NEW.store_id;
  INSERT INTO message_append(conversation_id,organization_id,store_id,message_id,sequence)
  SELECT NEW.conversation_id,NEW.organization_id,NEW.store_id,NEW.id,message_sequence FROM conversation
  WHERE id=NEW.conversation_id AND organization_id=NEW.organization_id AND store_id=NEW.store_id;
END;
--> statement-breakpoint
CREATE TRIGGER message_append_delete_guard BEFORE DELETE ON message_append
WHEN EXISTS (SELECT 1 FROM message WHERE id=OLD.message_id)
BEGIN SELECT RAISE(ABORT,'MESSAGE_APPEND_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER message_append_insert_guard BEFORE INSERT ON message_append
WHEN EXISTS (SELECT 1 FROM message_append WHERE message_id=NEW.message_id OR (conversation_id=NEW.conversation_id AND sequence=NEW.sequence))
  OR NOT EXISTS (SELECT 1 FROM conversation JOIN message ON message.conversation_id=conversation.id
    AND message.organization_id=conversation.organization_id AND message.store_id=conversation.store_id
    WHERE message.id=NEW.message_id AND conversation.id=NEW.conversation_id AND conversation.organization_id=NEW.organization_id
      AND conversation.store_id=NEW.store_id AND conversation.message_sequence=NEW.sequence)
BEGIN SELECT RAISE(ABORT,'MESSAGE_APPEND_INVALID'); END;
--> statement-breakpoint
CREATE TRIGGER message_append_update_guard BEFORE UPDATE ON message_append
BEGIN SELECT RAISE(ABORT,'MESSAGE_APPEND_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER message_insert_immutable BEFORE INSERT ON message
WHEN EXISTS (
  SELECT 1 FROM message AS previous WHERE previous.store_id=NEW.store_id AND previous.conversation_id=NEW.conversation_id
    AND previous.platform_message_id=NEW.platform_message_id AND (
      previous.content IS NOT NEW.content OR previous.sender_id IS NOT NEW.sender_id OR previous.sender_type IS NOT NEW.sender_type
      OR previous.direction IS NOT NEW.direction OR previous.event_at IS NOT NEW.event_at OR previous.is_image IS NOT NEW.is_image)
)
BEGIN SELECT RAISE(ABORT,'MESSAGE_ID_CONFLICT'); END;
--> statement-breakpoint
CREATE TRIGGER message_update_immutable BEFORE UPDATE ON message
WHEN OLD.platform_message_id NOT LIKE 'sent:%' AND (
 OLD.id IS NOT NEW.id OR OLD.organization_id IS NOT NEW.organization_id OR OLD.store_id IS NOT NEW.store_id
 OR OLD.conversation_id IS NOT NEW.conversation_id OR OLD.platform_message_id IS NOT NEW.platform_message_id
 OR OLD.content IS NOT NEW.content OR OLD.sender_id IS NOT NEW.sender_id OR OLD.sender_type IS NOT NEW.sender_type
 OR OLD.direction IS NOT NEW.direction OR OLD.event_at IS NOT NEW.event_at OR OLD.is_image IS NOT NEW.is_image
 OR (OLD.ingest_mode IS NOT NEW.ingest_mode AND NOT(OLD.ingest_mode='backfill' AND NEW.ingest_mode='incremental'
  AND EXISTS(SELECT 1 FROM ozon_push_live_message WHERE message_id=OLD.id AND organization_id=OLD.organization_id AND store_id=OLD.store_id AND conversation_id=OLD.conversation_id)))
 OR OLD.received_at IS NOT NEW.received_at)
BEGIN SELECT RAISE(ABORT,'MESSAGE_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER policy_version_immutable_delete BEFORE DELETE ON policy_version
WHEN EXISTS (SELECT 1 FROM reply_policy WHERE organization_id=OLD.organization_id AND id=OLD.policy_id)
BEGIN SELECT RAISE(ABORT,'policy version is immutable'); END;
--> statement-breakpoint
CREATE TRIGGER policy_version_immutable_replace BEFORE INSERT ON policy_version
WHEN EXISTS (SELECT 1 FROM policy_version WHERE organization_id=NEW.organization_id AND policy_id=NEW.policy_id AND revision=NEW.revision)
BEGIN SELECT RAISE(ABORT,'policy version is immutable'); END;
--> statement-breakpoint
CREATE TRIGGER policy_version_immutable_update BEFORE UPDATE ON policy_version
BEGIN SELECT RAISE(ABORT,'policy version is immutable'); END;
--> statement-breakpoint
CREATE TRIGGER posting_cost_snapshot_immutable BEFORE UPDATE ON posting_cost_snapshot
BEGIN SELECT RAISE(ABORT,'POSTING_COST_SNAPSHOT_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER posting_observation_immutable BEFORE UPDATE ON posting_observation
BEGIN SELECT RAISE(ABORT,'POSTING_OBSERVATION_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER product_costing_no_overlap BEFORE INSERT ON product_costing
BEGIN
  UPDATE product_costing SET valid_to=NEW.valid_from
    WHERE organization_id=NEW.organization_id AND store_id=NEW.store_id AND product_id=NEW.product_id
      AND valid_to IS NULL AND valid_from<NEW.valid_from AND NEW.valid_to IS NULL;
  SELECT RAISE(ABORT,'PRODUCT_COSTING_OVERLAP') WHERE EXISTS(
    SELECT 1 FROM product_costing c WHERE c.store_id=NEW.store_id AND c.product_id=NEW.product_id
      AND c.valid_from<COALESCE(NEW.valid_to,8640000000000001) AND NEW.valid_from<COALESCE(c.valid_to,8640000000000001));
END;
--> statement-breakpoint
CREATE TRIGGER product_fields_insert AFTER INSERT ON product
BEGIN
 UPDATE product SET
  offer_id=COALESCE(json_extract(facts,'$.offerId'),json_extract(listing,'$.offerId')),
  sku=COALESCE(json_extract(facts,'$.sku'),json_extract(listing,'$.sku')),
  name=json_extract(facts,'$.name'),
  price=json_extract(facts,'$.price'),
  currency=json_extract(facts,'$.currency'),
  archived=CASE WHEN COALESCE(json_extract(facts,'$.archived'),0)=1 OR COALESCE(json_extract(listing,'$.archived'),0)=1 THEN 1 WHEN json_extract(facts,'$.archived') IS NULL AND json_extract(listing,'$.archived') IS NULL THEN NULL ELSE 0 END,
  listed_at=CASE WHEN json_extract(facts,'$.createdAt') IS NULL THEN NULL
    ELSE CAST(ROUND((julianday(json_extract(facts,'$.createdAt'))-2440587.5)*86400000) AS INTEGER) END,
  primary_image=COALESCE(json_extract(facts,'$.primaryImage'),json_extract(facts,'$.images[0]')),
  has_fbo_stocks=json_extract(listing,'$.hasFboStocks'),
  has_fbs_stocks=json_extract(listing,'$.hasFbsStocks')
 WHERE store_id=NEW.store_id AND id=NEW.id;
END;
--> statement-breakpoint
CREATE TRIGGER product_fields_update AFTER UPDATE OF listing,facts ON product
BEGIN
 UPDATE product SET
  offer_id=COALESCE(json_extract(facts,'$.offerId'),json_extract(listing,'$.offerId')),
  sku=COALESCE(json_extract(facts,'$.sku'),json_extract(listing,'$.sku')),
  name=json_extract(facts,'$.name'),
  price=json_extract(facts,'$.price'),
  currency=json_extract(facts,'$.currency'),
  archived=CASE WHEN COALESCE(json_extract(facts,'$.archived'),0)=1 OR COALESCE(json_extract(listing,'$.archived'),0)=1 THEN 1 WHEN json_extract(facts,'$.archived') IS NULL AND json_extract(listing,'$.archived') IS NULL THEN NULL ELSE 0 END,
  listed_at=CASE WHEN json_extract(facts,'$.createdAt') IS NULL THEN NULL
    ELSE CAST(ROUND((julianday(json_extract(facts,'$.createdAt'))-2440587.5)*86400000) AS INTEGER) END,
  primary_image=COALESCE(json_extract(facts,'$.primaryImage'),json_extract(facts,'$.images[0]')),
  has_fbo_stocks=json_extract(listing,'$.hasFboStocks'),
  has_fbs_stocks=json_extract(listing,'$.hasFbsStocks')
 WHERE store_id=NEW.store_id AND id=NEW.id;
END;
--> statement-breakpoint
CREATE TRIGGER product_sku_insert AFTER INSERT ON product BEGIN
 DELETE FROM product_alias WHERE organization_id=NEW.organization_id AND store_id=NEW.store_id AND kind='sku' AND product_id=NEW.id;
 INSERT OR IGNORE INTO product_alias(organization_id,store_id,kind,alias,product_id,source)
 SELECT DISTINCT organization_id,store_id,'sku',sku,product_id,source FROM (
  SELECT organization_id,store_id,product.id AS product_id,sku,'list' AS source FROM product WHERE store_id=NEW.store_id AND id=NEW.id AND sku IS NOT NULL
  UNION ALL SELECT organization_id,store_id,product.id AS product_id,json_extract(product.facts,'$.sku'),'details' FROM product WHERE product.store_id=NEW.store_id AND product.id=NEW.id AND json_extract(product.facts,'$.sku') IS NOT NULL
  UNION ALL SELECT organization_id,store_id,product.id AS product_id,json_extract(alias.value,'$.sku'),'details' FROM product,json_each(product.facts,'$.sources') AS alias
    WHERE product.store_id=NEW.store_id AND product.id=NEW.id
 ) WHERE typeof(sku)='text' AND length(sku) BETWEEN 1 AND 40
  AND sku NOT GLOB '*[^0-9]*' AND (sku='0' OR substr(sku,1,1)!='0');
 INSERT OR IGNORE INTO product_alias(organization_id,store_id,kind,alias,product_id,source)
 SELECT NEW.organization_id,NEW.store_id,'offer',NEW.offer_id,NEW.id,'merchant' WHERE NEW.offer_id IS NOT NULL;
END;
--> statement-breakpoint
CREATE TRIGGER product_sku_update AFTER UPDATE OF listing,facts,sku,offer_id ON product BEGIN
 DELETE FROM product_alias WHERE organization_id=NEW.organization_id AND store_id=NEW.store_id AND kind='sku' AND product_id=NEW.id;
 DELETE FROM product_alias WHERE organization_id=NEW.organization_id AND store_id=NEW.store_id AND kind='offer' AND product_id=NEW.id AND source='merchant';
 INSERT OR IGNORE INTO product_alias(organization_id,store_id,kind,alias,product_id,source)
 SELECT DISTINCT organization_id,store_id,'sku',sku,product_id,source FROM (
  SELECT organization_id,store_id,product.id AS product_id,sku,'list' AS source FROM product WHERE store_id=NEW.store_id AND id=NEW.id AND sku IS NOT NULL
  UNION ALL SELECT organization_id,store_id,product.id AS product_id,json_extract(product.facts,'$.sku'),'details' FROM product WHERE product.store_id=NEW.store_id AND product.id=NEW.id AND json_extract(product.facts,'$.sku') IS NOT NULL
  UNION ALL SELECT organization_id,store_id,product.id AS product_id,json_extract(alias.value,'$.sku'),'details' FROM product,json_each(product.facts,'$.sources') AS alias
    WHERE product.store_id=NEW.store_id AND product.id=NEW.id
 ) WHERE typeof(sku)='text' AND length(sku) BETWEEN 1 AND 40
  AND sku NOT GLOB '*[^0-9]*' AND (sku='0' OR substr(sku,1,1)!='0');
 INSERT OR IGNORE INTO product_alias(organization_id,store_id,kind,alias,product_id,source)
 SELECT NEW.organization_id,NEW.store_id,'offer',NEW.offer_id,NEW.id,'merchant' WHERE NEW.offer_id IS NOT NULL;
END;
--> statement-breakpoint
CREATE TRIGGER product_sku_view_delete INSTEAD OF DELETE ON product_sku
BEGIN
  DELETE FROM product_alias WHERE organization_id=OLD.organization_id AND store_id=OLD.store_id AND kind='sku' AND alias=OLD.sku AND product_id=OLD.product_id AND source=OLD.source;
END;
--> statement-breakpoint
CREATE TRIGGER product_sku_view_insert INSTEAD OF INSERT ON product_sku
BEGIN
  INSERT OR IGNORE INTO product_alias(organization_id,store_id,kind,alias,product_id,source)
  VALUES(NEW.`organization_id`,NEW.`store_id`,'sku',NEW.`sku`,NEW.`product_id`,NEW.`source`);
END;
--> statement-breakpoint
CREATE TRIGGER product_sku_view_update INSTEAD OF UPDATE ON product_sku
BEGIN
  DELETE FROM product_alias WHERE organization_id=OLD.organization_id AND store_id=OLD.store_id AND kind='sku' AND alias=OLD.sku AND product_id=OLD.product_id AND source=OLD.source;
  INSERT OR IGNORE INTO product_alias(organization_id,store_id,kind,alias,product_id,source)
  VALUES(NEW.organization_id,NEW.store_id,'sku',NEW.sku,NEW.product_id,NEW.source);
END;
--> statement-breakpoint
CREATE TRIGGER product_snapshot_immutable BEFORE UPDATE ON product_source_snapshot
BEGIN SELECT RAISE(ABORT,'PRODUCT_SNAPSHOT_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER product_sync_state_insert AFTER INSERT ON product
BEGIN
  INSERT INTO product_sync_state(organization_id,store_id,product_id,epoch,generation,revision,state,attempt,due_at,error)
  VALUES(NEW.organization_id,NEW.store_id,NEW.id,NEW.detail_epoch,NEW.detail_generation,NEW.detail_revision,NEW.detail_state,NEW.detail_attempt,NEW.detail_due_at,NEW.detail_error)
  ON CONFLICT(store_id,product_id) DO UPDATE SET epoch=excluded.epoch,generation=excluded.generation,revision=excluded.revision,
    state=excluded.state,attempt=excluded.attempt,due_at=excluded.due_at,error=excluded.error;
END;
--> statement-breakpoint
CREATE TRIGGER product_sync_state_update AFTER UPDATE OF detail_epoch,detail_generation,detail_revision,detail_state,detail_attempt,detail_due_at,detail_error ON product
BEGIN
  INSERT INTO product_sync_state(organization_id,store_id,product_id,epoch,generation,revision,state,attempt,due_at,error)
  VALUES(NEW.organization_id,NEW.store_id,NEW.id,NEW.detail_epoch,NEW.detail_generation,NEW.detail_revision,NEW.detail_state,NEW.detail_attempt,NEW.detail_due_at,NEW.detail_error)
  ON CONFLICT(store_id,product_id) DO UPDATE SET epoch=excluded.epoch,generation=excluded.generation,revision=excluded.revision,
    state=excluded.state,attempt=excluded.attempt,due_at=excluded.due_at,error=excluded.error;
END;
--> statement-breakpoint
CREATE TRIGGER push_control_updated AFTER UPDATE ON conversation_control
WHEN OLD.schema_version IS NOT NEW.schema_version OR OLD.version IS NOT NEW.version
  OR OLD.control_epoch IS NOT NEW.control_epoch OR OLD.sequence IS NOT NEW.sequence
  OR OLD.lifecycle IS NOT NEW.lifecycle OR OLD.reception IS NOT NEW.reception
  OR OLD.work_status IS NOT NEW.work_status OR OLD.assigned_member_id IS NOT NEW.assigned_member_id
BEGIN
 INSERT INTO store_change_revision(store_id,organization_id,revision) VALUES(NEW.store_id,NEW.organization_id,1)
 ON CONFLICT(store_id) DO UPDATE SET revision=revision+1;
END;
--> statement-breakpoint
CREATE TRIGGER push_endpoint_changed AFTER INSERT ON store_push_endpoint BEGIN
 INSERT INTO store_change_revision(store_id,organization_id,revision) VALUES(NEW.store_id,NEW.organization_id,1)
 ON CONFLICT(store_id) DO UPDATE SET revision=revision+1;
END;
--> statement-breakpoint
CREATE TRIGGER push_endpoint_fence AFTER UPDATE OF mode,endpoint_id ON store_push_endpoint
WHEN NEW.cutover_at IS NOT NULL OR OLD.cutover_at IS NOT NULL BEGIN
 UPDATE store_coordinator SET fence=fence+1,lease_token=NULL,lease_until=NULL,lease_source=NULL,commit_token=NULL
 WHERE store_id=NEW.store_id AND organization_id=NEW.organization_id;
END;
--> statement-breakpoint
CREATE TRIGGER push_endpoint_updated AFTER UPDATE ON store_push_endpoint BEGIN
 INSERT INTO store_change_revision(store_id,organization_id,revision) VALUES(NEW.store_id,NEW.organization_id,1)
 ON CONFLICT(store_id) DO UPDATE SET revision=revision+1;
END;
--> statement-breakpoint
CREATE TRIGGER push_event_changed AFTER UPDATE OF state ON ozon_push_event BEGIN
 INSERT INTO store_change_revision(store_id,organization_id,revision) VALUES(NEW.store_id,NEW.organization_id,1)
 ON CONFLICT(store_id) DO UPDATE SET revision=revision+1;
END;
--> statement-breakpoint
CREATE TRIGGER push_event_created AFTER INSERT ON ozon_push_event BEGIN
 INSERT INTO store_change_revision(store_id,organization_id,revision) VALUES(NEW.store_id,NEW.organization_id,1)
 ON CONFLICT(store_id) DO UPDATE SET revision=revision+1;
END;
--> statement-breakpoint
CREATE TRIGGER push_live_proof_immutable BEFORE UPDATE ON ozon_push_live_message BEGIN SELECT RAISE(ABORT,'PUSH_LIVE_PROOF_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER push_message_changed AFTER INSERT ON message BEGIN
 INSERT INTO store_change_revision(store_id,organization_id,revision) VALUES(NEW.store_id,NEW.organization_id,1)
 ON CONFLICT(store_id) DO UPDATE SET revision=revision+1;
END;
--> statement-breakpoint
CREATE TRIGGER push_message_status_changed AFTER UPDATE OF is_read,platform_message_id,ingest_mode ON message
WHEN OLD.is_read IS NOT NEW.is_read OR OLD.platform_message_id IS NOT NEW.platform_message_id OR OLD.ingest_mode IS NOT NEW.ingest_mode BEGIN
 INSERT INTO store_change_revision(store_id,organization_id,revision,message_status_revision) VALUES(NEW.store_id,NEW.organization_id,1,1)
 ON CONFLICT(store_id) DO UPDATE SET revision=revision+1,message_status_revision=message_status_revision+1;
END;
--> statement-breakpoint
CREATE TRIGGER push_message_updated AFTER UPDATE ON message
WHEN OLD.content IS NOT NEW.content OR OLD.platform_message_id IS NOT NEW.platform_message_id
  OR OLD.sender_id IS NOT NEW.sender_id OR OLD.sender_type IS NOT NEW.sender_type
  OR OLD.event_at IS NOT NEW.event_at OR OLD.is_image IS NOT NEW.is_image
  OR OLD.order_number IS NOT NEW.order_number OR OLD.sku IS NOT NEW.sku
BEGIN
 INSERT INTO store_change_revision(store_id,organization_id,revision) VALUES(NEW.store_id,NEW.organization_id,1)
 ON CONFLICT(store_id) DO UPDATE SET revision=revision+1;
END;
--> statement-breakpoint
CREATE TRIGGER push_product_changed AFTER INSERT ON product BEGIN
 INSERT INTO store_change_revision(store_id,organization_id,revision) VALUES(NEW.store_id,NEW.organization_id,1)
 ON CONFLICT(store_id) DO UPDATE SET revision=revision+1;
END;
--> statement-breakpoint
CREATE TRIGGER push_product_updated AFTER UPDATE OF facts,detail_state ON product
WHEN OLD.facts IS NOT NEW.facts OR OLD.detail_state IS NOT NEW.detail_state
BEGIN
 INSERT INTO store_change_revision(store_id,organization_id,revision) VALUES(NEW.store_id,NEW.organization_id,1)
 ON CONFLICT(store_id) DO UPDATE SET revision=revision+1;
END;
--> statement-breakpoint
CREATE TRIGGER push_source_created AFTER INSERT ON store_sync_source BEGIN
 INSERT INTO store_change_revision(store_id,organization_id,revision) VALUES(NEW.store_id,NEW.organization_id,1)
 ON CONFLICT(store_id) DO UPDATE SET revision=revision+1;
END;
--> statement-breakpoint
CREATE TRIGGER push_source_updated AFTER UPDATE OF enabled,epoch,credential_version,last_error,failures ON store_sync_source
WHEN OLD.enabled IS NOT NEW.enabled
  OR OLD.epoch IS NOT NEW.epoch
  OR OLD.credential_version IS NOT NEW.credential_version
  OR OLD.last_error IS NOT NEW.last_error
  OR OLD.failures IS NOT NEW.failures
BEGIN
 INSERT INTO store_change_revision(store_id,organization_id,revision) VALUES(NEW.store_id,NEW.organization_id,1)
 ON CONFLICT(store_id) DO UPDATE SET revision=revision+1;
END;
--> statement-breakpoint
CREATE TRIGGER reply_policy_insert_publication_guard BEFORE INSERT ON reply_policy
WHEN NEW.published_revision IS NOT NULL
BEGIN
  SELECT CASE WHEN NEW.published_revision<>1 OR NEW.version<>1 OR NEW.draft_revision<>1
    OR NEW.tested_revision IS NOT 1 OR NEW.enabled<>1 OR NEW.draft_base_revision IS NOT 1
    OR NEW.tested_time_zone IS NULL OR NEW.published_time_zone IS NOT NEW.tested_time_zone
    OR NEW.tested_time_zone<>COALESCE((SELECT time_zone FROM company_settings WHERE organization_id=NEW.organization_id),'UTC')
    THEN RAISE(ABORT,'invalid policy publication') END;
END;
--> statement-breakpoint
CREATE TRIGGER reply_policy_insert_snapshot AFTER INSERT ON reply_policy
WHEN NEW.published_revision IS NOT NULL
BEGIN
  INSERT INTO policy_version (organization_id,policy_id,revision,schema_version,config,time_zone,published_by,published_at,request_id,rollback_of)
  VALUES (NEW.organization_id,NEW.id,NEW.published_revision,1,NEW.draft_config,NEW.published_time_zone,NEW.published_by,NEW.published_at,NEW.published_request_id,NULL);
END;
--> statement-breakpoint
CREATE TRIGGER reply_policy_publish_guard BEFORE UPDATE OF published_revision ON reply_policy
WHEN NEW.published_revision IS NOT OLD.published_revision
BEGIN
  SELECT CASE WHEN NEW.published_revision IS NOT COALESCE(OLD.published_revision,0)+1
    OR NEW.enabled<>1 OR NEW.version<>OLD.version+1
    OR NOT (
      (OLD.tested_revision IS OLD.draft_revision AND NEW.draft_config IS OLD.draft_config
        AND OLD.tested_time_zone IS NOT NULL AND NEW.published_time_zone IS OLD.tested_time_zone)
      OR (NEW.draft_revision=OLD.draft_revision+1 AND NEW.tested_revision IS NEW.draft_revision
        AND NEW.tested_time_zone IS NOT NULL AND NEW.published_time_zone IS NEW.tested_time_zone
        AND NEW.tested_time_zone=COALESCE((SELECT time_zone FROM company_settings WHERE organization_id=NEW.organization_id),'UTC')
        AND NEW.draft_base_revision IS NEW.published_revision AND NEW.draft_rollback_of IS NULL)
    ) THEN RAISE(ABORT,'invalid policy publication') END;
END;
--> statement-breakpoint
CREATE TRIGGER reply_policy_publish_snapshot AFTER UPDATE OF published_revision ON reply_policy
WHEN NEW.published_revision IS NOT OLD.published_revision
BEGIN
  INSERT INTO policy_version (organization_id,policy_id,revision,schema_version,config,time_zone,published_by,published_at,request_id,rollback_of)
  VALUES (NEW.organization_id,NEW.id,NEW.published_revision,1,NEW.draft_config,NEW.published_time_zone,NEW.published_by,NEW.published_at,NEW.published_request_id,NEW.draft_rollback_of);
END;
--> statement-breakpoint
CREATE TRIGGER runtime_agent_binding_immutable BEFORE UPDATE ON runtime_agent_binding
WHEN NEW.instance_id<>OLD.instance_id OR NEW.kind<>OLD.kind OR NEW.run_id<>OLD.run_id OR NEW.uid<>OLD.uid
 OR NEW.definition<>OLD.definition OR NEW.fingerprint<>OLD.fingerprint OR NEW.created_at<>OLD.created_at
 OR (OLD.receipt IS NOT NULL AND NEW.receipt IS NOT OLD.receipt)
BEGIN SELECT RAISE(ABORT,'RUNTIME_BINDING_IMMUTABLE'); END;
--> statement-breakpoint
CREATE TRIGGER send_attempt_insert_guard BEFORE INSERT ON send_attempt
BEGIN
  SELECT (CASE WHEN EXISTS (SELECT 1 FROM send_intent WHERE controller_id=NEW.controller_id AND id=NEW.intent_id AND state='canceled')
    THEN RAISE(ABORT,'REPLY_CANCELLATION_CONFLICT') END);
  SELECT (CASE WHEN NOT EXISTS (SELECT 1 FROM send_intent WHERE controller_id=NEW.controller_id AND id=NEW.intent_id AND organization_id=NEW.organization_id AND store_id=NEW.store_id AND conversation_id=NEW.conversation_id AND revision>=NEW.revision)
    THEN RAISE(ABORT,'REPLY_SCOPE_MISMATCH') END);
  SELECT (CASE WHEN EXISTS (SELECT 1 FROM send_attempt AS saved WHERE saved.controller_id=NEW.controller_id AND saved.id=NEW.id
    AND ((saved.organization_id IS NOT NEW.organization_id OR saved.store_id IS NOT NEW.store_id OR saved.conversation_id IS NOT NEW.conversation_id OR saved.intent_id IS NOT NEW.intent_id OR saved.started_at IS NOT NEW.started_at OR saved.deadline_at IS NOT NEW.deadline_at) OR (saved.revision=NEW.revision AND (saved.state IS NOT NEW.state OR saved.finished_at IS NOT NEW.finished_at OR saved.http_status IS NOT NEW.http_status OR saved.provider_result IS NOT NEW.provider_result OR saved.error_code IS NOT NEW.error_code)) OR (NEW.revision>saved.revision AND saved.state IN ('sent','failed','unknown') AND NEW.state<>saved.state)))
    THEN RAISE(ABORT,'REPLY_PROJECTION_CONFLICT') END);
END;
--> statement-breakpoint
CREATE TRIGGER send_attempt_update_guard BEFORE UPDATE ON send_attempt
BEGIN
  SELECT (CASE WHEN NEW.controller_id<>OLD.controller_id OR NEW.id<>OLD.id OR NEW.organization_id IS NOT OLD.organization_id OR NEW.store_id IS NOT OLD.store_id OR NEW.conversation_id IS NOT OLD.conversation_id OR NEW.intent_id IS NOT OLD.intent_id OR NEW.started_at IS NOT OLD.started_at OR NEW.deadline_at IS NOT OLD.deadline_at OR NEW.revision<=OLD.revision
    OR (OLD.state IN ('sent','failed','unknown') AND NEW.state<>OLD.state)
    THEN RAISE(ABORT,'REPLY_PROJECTION_CONFLICT') END);
END;
--> statement-breakpoint
CREATE TRIGGER send_intent_insert_guard BEFORE INSERT ON send_intent
BEGIN
  SELECT (CASE WHEN NEW.schema_version=2 AND NOT EXISTS (
    SELECT 1 FROM ai_execution execution
    WHERE execution.id=NEW.ai_run_id AND execution.controller_id=NEW.controller_id
      AND execution.organization_id=NEW.organization_id AND execution.store_id=NEW.store_id AND execution.conversation_id=NEW.conversation_id
      AND execution.reply IS NOT NULL
      AND json_extract(execution.reply,'$.id')=NEW.id AND json_extract(execution.reply,'$.body')=NEW.body
      AND json_extract(execution.reply,'$.platformThreadId')=NEW.platform_thread_id
      AND json_extract(execution.reply,'$.credentialVersion')=NEW.credential_version
      AND json_extract(execution.payload,'$.run.controlEpoch')=NEW.control_epoch)
    THEN RAISE(ABORT,'REPLY_AI_INTENT_MISMATCH') END);
  SELECT (CASE WHEN NEW.state='canceled' AND (EXISTS (SELECT 1 FROM send_intent AS saved WHERE saved.controller_id=NEW.controller_id AND saved.id=NEW.id AND NEW.revision>saved.revision AND saved.state NOT IN ('queued','canceled')) OR EXISTS (SELECT 1 FROM send_attempt WHERE controller_id=NEW.controller_id AND intent_id=NEW.id))
    THEN RAISE(ABORT,'REPLY_CANCELLATION_CONFLICT') END);
  SELECT (CASE WHEN NOT EXISTS (SELECT 1 FROM conversation_control WHERE controller_id=NEW.controller_id AND organization_id=NEW.organization_id AND store_id=NEW.store_id AND conversation_id=NEW.conversation_id)
    THEN RAISE(ABORT,'REPLY_SCOPE_MISMATCH') END);
  SELECT (CASE WHEN EXISTS (SELECT 1 FROM send_intent AS saved WHERE saved.controller_id=NEW.controller_id AND saved.id=NEW.id
    AND ((saved.organization_id IS NOT NEW.organization_id OR saved.store_id IS NOT NEW.store_id OR saved.conversation_id IS NOT NEW.conversation_id OR saved.schema_version IS NOT NEW.schema_version OR saved.ai_run_id IS NOT NEW.ai_run_id OR saved.command_id IS NOT NEW.command_id OR saved.actor_user_id IS NOT NEW.actor_user_id OR saved.actor_member_id IS NOT NEW.actor_member_id OR saved.body IS NOT NEW.body OR saved.body_hash IS NOT NEW.body_hash OR saved.platform_thread_id IS NOT NEW.platform_thread_id OR saved.credential_version IS NOT NEW.credential_version OR saved.control_epoch IS NOT NEW.control_epoch OR saved.created_at IS NOT NEW.created_at) OR (saved.revision=NEW.revision AND (saved.state IS NOT NEW.state OR saved.updated_at IS NOT NEW.updated_at OR saved.due_at IS NOT NEW.due_at OR saved.last_error IS NOT NEW.last_error)) OR (NEW.revision>saved.revision AND (NEW.updated_at<saved.updated_at OR (saved.state IN ('sent','failed','unknown','skipped','canceled') AND NEW.state<>saved.state)))))
    THEN RAISE(ABORT,'REPLY_PROJECTION_CONFLICT') END);
END;
--> statement-breakpoint
CREATE TRIGGER send_intent_update_guard BEFORE UPDATE ON send_intent
BEGIN
  SELECT (CASE WHEN NEW.state='canceled' AND (OLD.state NOT IN ('queued','canceled') OR EXISTS (SELECT 1 FROM send_attempt WHERE controller_id=NEW.controller_id AND intent_id=NEW.id))
    THEN RAISE(ABORT,'REPLY_CANCELLATION_CONFLICT') END);
  SELECT (CASE WHEN NEW.controller_id<>OLD.controller_id OR NEW.id<>OLD.id OR NEW.organization_id IS NOT OLD.organization_id OR NEW.store_id IS NOT OLD.store_id OR NEW.conversation_id IS NOT OLD.conversation_id OR NEW.schema_version IS NOT OLD.schema_version OR NEW.ai_run_id IS NOT OLD.ai_run_id OR NEW.command_id IS NOT OLD.command_id OR NEW.actor_user_id IS NOT OLD.actor_user_id OR NEW.actor_member_id IS NOT OLD.actor_member_id OR NEW.body IS NOT OLD.body OR NEW.body_hash IS NOT OLD.body_hash OR NEW.platform_thread_id IS NOT OLD.platform_thread_id OR NEW.credential_version IS NOT OLD.credential_version OR NEW.control_epoch IS NOT OLD.control_epoch OR NEW.created_at IS NOT OLD.created_at OR NEW.revision<=OLD.revision OR NEW.updated_at<OLD.updated_at
    OR (OLD.state IN ('sent','failed','unknown','skipped','canceled') AND NEW.state<>OLD.state)
    THEN RAISE(ABORT,'REPLY_PROJECTION_CONFLICT') END);
END;
--> statement-breakpoint
CREATE TRIGGER store_sync_lifecycle AFTER UPDATE OF status,credential_version ON store
WHEN (NEW.status IN ('paused','disconnected') AND NEW.status IS NOT OLD.status) OR NEW.credential_version<>OLD.credential_version
BEGIN
 UPDATE store_sync_source SET enabled=0,epoch=epoch+1,updated_at=CAST(unixepoch('subsecond')*1000 AS INTEGER) WHERE store_id=NEW.id AND organization_id=NEW.organization_id;
 UPDATE store_coordinator SET fence=fence+1,lease_source=NULL,lease_token=NULL,lease_until=NULL,commit_token=NULL WHERE store_id=NEW.id AND organization_id=NEW.organization_id;
END;
