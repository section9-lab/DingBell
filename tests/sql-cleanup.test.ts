import assert from 'node:assert/strict';
import { test } from 'node:test';
import { Miniflare } from 'miniflare';
import { applyMigrations } from './fixtures/migrations.ts';

test('the final schema removes retired budget and chunk-evidence SQL objects', { timeout: 60_000 }, async context => {
  const mf = new Miniflare({
    modules: true,
    script: 'export default {fetch(){return new Response("fixture")}}',
    compatibilityDate: '2026-06-01',
    d1Databases: { DB: crypto.randomUUID() },
  });
  context.after(() => mf.dispose());
  const db = await mf.getD1Database('DB');
  await applyMigrations(db);

  const retired = await db.prepare(`SELECT name FROM sqlite_master
    WHERE type='table' AND name IN ('ai_budget','ai_budget_audit','budget_reconciliation_state','ai_knowledge_evidence')`).all();
  assert.deepEqual(retired.results, []);

  const budgetColumn = await db.prepare(`SELECT name FROM pragma_table_info('ai_execution') WHERE name='budget_id'`).all();
  assert.deepEqual(budgetColumn.results, []);

  for (const [table, column] of [['product', 'list_source_updated_at'], ['product', 'facts_source_updated_at'], ['product_source_snapshot', 'source_updated_at']] as const) {
    const sourceTimestamp = await db.prepare(`SELECT name FROM pragma_table_info('${table}') WHERE name='${column}'`).all();
    assert.deepEqual(sourceTimestamp.results, [], `${table}.${column} must not retain the unused source timestamp`);
  }
  const postingTime = await db.prepare(`SELECT name FROM pragma_table_info('posting') WHERE name IN ('order_at','order_time_source') ORDER BY name`).all<{ name: string }>();
  assert.deepEqual(postingTime.results.map(row => row.name), ['order_at', 'order_time_source']);

  const indexes = await db.prepare(`SELECT name FROM sqlite_master
    WHERE type='index' AND name IN (
      'product_profile_attributes_due_idx',
      'product_profile_description_due_idx',
      'conversation_activity_org_time_idx',
      'send_attempt_metrics_idx'
    ) ORDER BY name`).all<{ name: string }>();
  assert.deepEqual(indexes.results.map(row => row.name), [
    'conversation_activity_org_time_idx',
    'product_profile_attributes_due_idx',
    'product_profile_description_due_idx',
    'send_attempt_metrics_idx',
  ]);

  const coreAiTables = await db.prepare(`SELECT name FROM sqlite_master
    WHERE type='table' AND name IN ('ai_execution','ai_generation','ai_document_evidence','ai_fact_evidence','send_intent','send_attempt')
    ORDER BY name`).all<{ name: string }>();
  assert.deepEqual(coreAiTables.results.map(row => row.name), [
    'ai_document_evidence',
    'ai_execution',
    'ai_fact_evidence',
    'ai_generation',
    'send_attempt',
    'send_intent',
  ]);

  assert.deepEqual((await db.prepare('PRAGMA foreign_key_check').all()).results, []);
});
