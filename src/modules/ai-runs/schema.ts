import { sql } from 'drizzle-orm';
import { check,foreignKey,index,integer,primaryKey,sqliteTable,text,uniqueIndex } from 'drizzle-orm/sqlite-core';
import { conversation } from '../conversations/schema.ts';
import { organization } from '../identity/schema.ts';

export const aiExecution=sqliteTable('ai_execution',{
 id:text('id').primaryKey(),organizationId:text('organization_id').notNull(),storeId:text('store_id').notNull(),conversationId:text('conversation_id').notNull(),controllerId:text('controller_id').notNull(),
 payload:text('payload').notNull(),payloadHash:text('payload_hash').notNull(),config:text('config').notNull(),
 perGenerationMicros:integer('per_generation_micros').notNull(),reservedMicros:integer('reserved_micros').notNull(),maxGenerations:integer('max_generations').notNull(),
 generations:integer('generations').notNull().default(0),createdAt:integer('created_at').notNull(),receipt:text('receipt'),closure:text('closure'),commitToken:text('commit_token'),
 reply:text('reply'),repairDueAt:integer('repair_due_at').default(0),repairToken:text('repair_token'),
},table=>[
 foreignKey({columns:[table.conversationId,table.organizationId,table.storeId],foreignColumns:[conversation.id,conversation.organizationId,conversation.storeId]}).onDelete('restrict'),
 index('ai_execution_history_idx').on(table.organizationId,table.createdAt,table.id),
 index('ai_execution_repair_idx').on(table.repairDueAt,table.id),
 check('ai_execution_payload_valid',sql`json_valid(${table.payload}) AND json_type(${table.payload})='object' AND length(CAST(${table.payload} AS BLOB)) BETWEEN 1 AND 98304
  AND length(${table.payloadHash})=64 AND ${table.payloadHash} NOT GLOB '*[^0-9a-f]*' AND json_valid(${table.config}) AND json_type(${table.config})='object'`),
 check('ai_execution_amounts_valid',sql`typeof(${table.perGenerationMicros})='integer' AND ${table.perGenerationMicros} BETWEEN 0 AND 9007199254740991
  AND typeof(${table.reservedMicros})='integer' AND ${table.reservedMicros} BETWEEN 0 AND 9007199254740991 AND ${table.reservedMicros}=${table.perGenerationMicros}*${table.maxGenerations}`),
 check('ai_execution_generations_valid',sql`typeof(${table.maxGenerations})='integer' AND ${table.maxGenerations} BETWEEN 1 AND 8 AND typeof(${table.generations})='integer' AND ${table.generations} BETWEEN 0 AND ${table.maxGenerations}`),
 check('ai_execution_records_valid',sql`(${table.receipt} IS NULL OR (json_valid(${table.receipt}) AND json_type(${table.receipt})='object')) AND (${table.closure} IS NULL OR (json_valid(${table.closure}) AND json_type(${table.closure})='object')) AND (${table.reply} IS NULL OR (json_valid(${table.reply}) AND json_type(${table.reply})='object'))`),
 check('ai_execution_time_valid',sql`typeof(${table.createdAt})='integer' AND ${table.createdAt} BETWEEN 0 AND 8640000000000000`),
]);
export const aiGeneration=sqliteTable('ai_generation',{
 runId:text('run_id').notNull().references(()=>aiExecution.id,{onDelete:'restrict'}),sequence:integer('sequence').notNull(),claimedAt:integer('claimed_at').notNull(),
 usage:text('usage'),chargedMicros:integer('charged_micros'),settledAt:integer('settled_at'),
},table=>[
 primaryKey({columns:[table.runId,table.sequence]}),
 check('ai_generation_sequence_valid',sql`typeof(${table.sequence})='integer' AND ${table.sequence} BETWEEN 1 AND 8`),
 check('ai_generation_time_valid',sql`typeof(${table.claimedAt})='integer' AND ${table.claimedAt} BETWEEN 0 AND 8640000000000000 AND (${table.settledAt} IS NULL OR (typeof(${table.settledAt})='integer' AND ${table.settledAt} BETWEEN ${table.claimedAt} AND 8640000000000000))`),
 check('ai_generation_settlement_valid',sql`(${table.usage} IS NULL AND ${table.chargedMicros} IS NULL AND ${table.settledAt} IS NULL) OR
  (${table.usage} IS NOT NULL AND json_valid(${table.usage}) AND json_type(${table.usage})='object' AND ${table.chargedMicros} IS NOT NULL AND typeof(${table.chargedMicros})='integer' AND ${table.chargedMicros} BETWEEN 0 AND 9007199254740991 AND ${table.settledAt} IS NOT NULL)`),
]);

export const aiFactEvidence=sqliteTable('ai_fact_evidence',{
 id:text('id').primaryKey(),runId:text('run_id').notNull().references(()=>aiExecution.id,{onDelete:'restrict'}),
 organizationId:text('organization_id').notNull(),storeId:text('store_id').notNull(),conversationId:text('conversation_id').notNull(),
 kind:text('kind').notNull(),ref:text('ref').notNull(),snapshotHash:text('snapshot_hash').notNull(),snapshot:text('snapshot').notNull(),
 observedAt:integer('observed_at').notNull(),createdAt:integer('created_at').notNull(),
},table=>[
 index('ai_fact_evidence_run_idx').on(table.runId,table.kind,table.ref),
 uniqueIndex('ai_fact_evidence_snapshot_unique').on(table.runId,table.kind,table.ref,table.snapshotHash),
 check('ai_fact_evidence_scope_valid',sql`length(${table.organizationId}) BETWEEN 1 AND 256 AND length(${table.storeId}) BETWEEN 1 AND 256 AND length(${table.conversationId}) BETWEEN 1 AND 256`),
 check('ai_fact_evidence_kind_valid',sql`${table.kind} IN ('product','order')`),
 check('ai_fact_evidence_ref_valid',sql`length(${table.ref}) BETWEEN 1 AND 256`),
 check('ai_fact_evidence_hash_valid',sql`length(${table.snapshotHash})=64 AND ${table.snapshotHash} NOT GLOB '*[^0-9a-f]*'`),
 check('ai_fact_evidence_snapshot_valid',sql`json_valid(${table.snapshot}) AND json_type(${table.snapshot})='object'`),
 check('ai_fact_evidence_time_valid',sql`typeof(${table.observedAt})='integer' AND ${table.observedAt} BETWEEN 0 AND 8640000000000000 AND typeof(${table.createdAt})='integer' AND ${table.createdAt} BETWEEN 0 AND 8640000000000000`),
]);

export const aiLoopSnapshot=sqliteTable('ai_loop_snapshot',{
 runId:text('run_id').primaryKey(),organizationId:text('organization_id').notNull(),storeId:text('store_id').notNull(),
 conversationId:text('conversation_id').notNull(),payload:text('payload').notNull(),createdAt:integer('created_at').notNull(),
},table=>[
 index('ai_loop_snapshot_conversation_idx').on(table.organizationId,table.storeId,table.conversationId,table.createdAt),
 check('ai_loop_snapshot_payload_valid',sql`json_valid(${table.payload}) AND json_type(${table.payload})='object' AND length(CAST(${table.payload} AS BLOB)) BETWEEN 2 AND 65536`),
]);

export const companyAiReceptionDefault=sqliteTable('company_ai_reception_default',{
 organizationId:text('organization_id').primaryKey().references(()=>organization.id,{onDelete:'cascade'}),
 enabled:integer('enabled').notNull(),updatedAt:integer('updated_at').notNull(),updatedBy:text('updated_by').notNull(),
},table=>[
 check('company_ai_reception_default_enabled_valid',sql`${table.enabled} IN (0,1)`),
 check('company_ai_reception_default_time_valid',sql`typeof(${table.updatedAt})='integer' AND ${table.updatedAt} BETWEEN 0 AND 8640000000000000`),
]);
