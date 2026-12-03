import { createHash } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import type { ExecutionStateSql, StateValue } from './state.ts';
import * as v from 'valibot';
import { toJsonSchema } from '@valibot/to-json-schema';
import type { ApplicationEnv } from '../../http.ts';
import type { AgentAuthority, AgentDefinition, AgentDriver, AgentKind, AgentReceipt } from '../../../packages/agent-runtime/contracts.ts';
import { SupportLedger, type SupportSql } from '../../modules/ai-runs/ledger.ts';
import { aiFetch } from '../../modules/ai-runs/transport.ts';
import { readAiExecution, bindAiExecutionReceipt, claimAiGeneration, settleAiGeneration, closeAiExecution } from '../../modules/ai-runs/storage.ts';
import { aiRunReader, matchingSupport } from '../../modules/ai-runs/execution.ts';
import type { ControlScope } from '../../modules/conversations/control-types.ts';
import { validateSupportConfig } from '../../modules/ai-runs/policy.ts';
import { findChatModel, resolveProviderKey } from '../../../packages/agent-runtime/catalog.ts';
import { supportInstructions, intakeInstructions } from '../../modules/ai-runs/policy.ts';
import { getConversationController } from '../../modules/conversations/control-bindings.ts';
import { createHandoffTool } from '../../modules/conversations/handoff-tool.ts';
import { createClassificationTool } from '../../modules/conversations/classification-tool.ts';
import { discoverAiKnowledge, readAiKnowledgeFile } from '../../modules/ai-runs/text-knowledge.ts';
import { createBashTool, createReadTool } from '../../modules/conversations/knowledge-agent-tool.ts';
import { createProductInfoTool, createOrderInfoTool } from '../../modules/conversations/fact-tool.ts';
import { createSendMessageTool } from '../../modules/conversations/send-message-tool.ts';
import { prepareAiMessage } from '../../modules/ai-runs/message-intent.ts';
import { recordAiProductFact, recordAiOrderFact } from '../../modules/ai-runs/fact-evidence.ts';
import { isOutboundPromptVersion } from '../../shared/ai-versions.ts';
import { frozenCompanyProvider } from '../../modules/company-model/runtime.ts';

type Row = { instance_id: string; kind: AgentKind; run_id: string; uid: string; definition: string; fingerprint: string; receipt: string | null };
type Environment = ApplicationEnv['Bindings'];
type CommonTool = { name: string; description: string; input: v.BaseSchema<unknown, unknown, v.BaseIssue<unknown>>; output: v.BaseSchema<unknown, unknown, v.BaseIssue<unknown>>; timeoutMs: number;
  run(context: { data: never; signal?: AbortSignal; toolCallId: string; log: { info(): void; warn(): void; error(): void }; step: { do<T>(name: string, action: () => Promise<T>): Promise<T> } }): Promise<{ output: unknown; terminate?: boolean }> };
// Non-JSON Valibot refinements are still enforced by tool() before any business effect.
const toolSchema=(schema:CommonTool['input']):Record<string,unknown>=>{const {$schema: _meta,...parameters}=toJsonSchema(schema,{errorMode:'ignore'});return parameters;};
const hash = (value: string) => createHash('sha256').update(value).digest('hex');
const instance = (_kind: AgentKind, id: string) => `ai-support:${id}`;

/** Business authority stays with the single SQLite writer. The World adapter calls this through authenticated internal RPC. */
export class BusinessAgentAuthority implements AgentAuthority {
  readonly database: D1Database; readonly env: Environment; readonly state:ExecutionStateSql;
  driver!: AgentDriver;
  readonly send: typeof fetch;
  constructor(database: D1Database, env: Environment, state:ExecutionStateSql, send: typeof fetch = fetch) { this.database = database; this.env = env; this.state=state; this.send = send; }
  private row(uid: string): Row {
    const row = this.state.prepare('SELECT * FROM runtime_agent_binding WHERE uid=?').get(uid) as unknown as Row | undefined;
    if (!row || hash(row.definition) !== row.fingerprint) throw new Error('AGENT_BINDING_UNAVAILABLE'); return row;
  }
  lookup(kind: AgentKind, id: string): { uid: string } | null {
    const row = this.state.prepare('SELECT uid FROM runtime_agent_binding WHERE instance_id=?').get(instance(kind,id));
    return row ? { uid: String(row.uid) } : null;
  }
  private sql(kind: AgentKind, id: string): SupportSql {
    const prefix = 'agent_'+hash(instance(kind,id)).slice(0,32);
    return { exec: (query, ...bindings) => ({ toArray: () => this.state.prepare(query.replace(/\bdingbell_(support_generation|support_cancel|support)\b/g, (_, name: string) => prefix+'_'+name)).all(...bindings as StateValue[]) }) };
  }
  support(id: string) { return new SupportLedger(this.sql('support',id)); }
  admitted(kind:AgentKind,id:string):{uid:string}|null {
    const binding=this.lookup(kind,id);if(!binding)return null;
    return this.row(binding.uid).receipt||this.state.prepare('SELECT 1 FROM runtime_platform_setting WHERE key=?').get('admission:'+binding.uid)?binding:null;
  }
  begin(kind:AgentKind,id:string,recovery=false):string {
    const binding=this.lookup(kind,id);if(!binding)throw new Error('AGENT_BINDING_UNAVAILABLE');
    this.state.transaction(()=>{
      const state=this.support(id).inspect();
      if(!state||state.closed||(!recovery&&state.cancellation)||(recovery&&!this.admitted(kind,id)))throw new Error('AGENT_DISPATCH_UNAVAILABLE');
      this.state.prepare('INSERT OR IGNORE INTO runtime_platform_setting VALUES(?,?)').run('admission:'+binding.uid,'started');
    });return binding.uid;
  }
  async prepare(kind: AgentKind, scope: ControlScope, id: string) {
    const env = this.env, db = this.database;
    const run = await readAiExecution(db,scope,id);
    if (!run) throw new Error('AGENT_PREPARATION_UNAVAILABLE');
    if (JSON.stringify(await aiRunReader(env)(scope,id)) !== JSON.stringify(run.payload.run)) throw new Error('AGENT_AUTHORITY_REVOKED');
    const existing = this.lookup(kind,id), uid = existing?.uid ?? await this.driver.create();
    const config = run.config.model;
    validateSupportConfig(run);
    const work = run.payload.run;
    const tools = this.tools(id, work, config.promptVersion);
    const definition: AgentDefinition = { uid, kind, requestId: id, acceptedAt: existing ? JSON.parse(this.row(uid).definition).acceptedAt as string : new Date().toISOString(),
      input: JSON.stringify(run.modelInput),
      instructions: (work.schemaVersion === 2 ? intakeInstructions : supportInstructions)(config.promptVersion),
      modelId: config.model, provider: config.provider, maxOutputTokens: config.maxOutputTokens,
      tools: tools.map(tool => ({ name: tool.name, description: tool.description, parameters: toolSchema(tool.input), timeoutMs: tool.timeoutMs })) };
    if(config.provider==='openai-compatible'){
      if(config.connection?.companyId!==scope.organizationId)throw new Error('AGENT_MODEL_SCOPE_MISMATCH');
      definition.modelConnection={baseUrl:config.connection.baseUrl,contextWindow:config.maxInputTokens,cost:{input:config.pricing.inputMicrosPerMillion/1000000,
        output:config.pricing.outputMicrosPerMillion/1000000,cacheRead:config.pricing.cacheReadMicrosPerMillion/1000000,cacheWrite:config.pricing.cacheWriteMicrosPerMillion/1000000}};
    }
    const encoded = JSON.stringify(definition);
    this.state.transaction(()=>{
      this.support(id).prepare(run);
      this.state.prepare('INSERT OR IGNORE INTO runtime_agent_binding(instance_id,kind,run_id,uid,definition,fingerprint,created_at) VALUES(?,?,?,?,?,?,?)').run(instance(kind,id),kind,id,uid,encoded,hash(encoded),Date.now());
      const saved = this.row(uid); if (saved.definition !== encoded) throw new Error('AGENT_PAYLOAD_CONFLICT');
    });
  }
  async describe(uid: string): Promise<AgentDefinition> { return JSON.parse(this.row(uid).definition) as AgentDefinition; }
  async apiKey(uid: string) { this.row(uid); return 'internal-provider-authority'; }
  async maintenance(candidate?:string):Promise<string|null> {
    if(candidate!==undefined){if(!/^wrun_[0-9A-HJKMNP-TV-Z]{26}$/.test(candidate))throw new Error('INVALID_MAINTENANCE_ID');this.state.prepare("INSERT OR IGNORE INTO runtime_platform_setting VALUES('maintenance',?)").run(candidate);}
    const row=this.state.prepare("SELECT value FROM runtime_platform_setting WHERE key='maintenance'").get();return row?String(row.value):null;
  }
  async receipt(uid: string): Promise<AgentReceipt | null> { const value = this.row(uid).receipt; return value ? JSON.parse(value) as AgentReceipt : null; }
  async bind(uid: string, value: AgentReceipt) {
    const receipt:AgentReceipt={submissionId:value.submissionId,uid:value.uid,acceptedAt:value.acceptedAt};
    const row = this.row(uid); if (receipt.uid !== uid || !/^\d+$/.test(receipt.submissionId)) throw new Error('AGENT_RECEIPT_CONFLICT');
    const prior = await this.receipt(uid); if (prior && JSON.stringify(prior) !== JSON.stringify(receipt)) throw new Error('AGENT_RECEIPT_CONFLICT');
    const state = this.support(row.run_id).inspect(); if (!state) throw new Error('AGENT_LEDGER_MISSING');
    const scope = state.run.payload.run.scope;
    this.support(row.run_id).bindReceipt(receipt); await bindAiExecutionReceipt(this.database,scope as ControlScope,row.run_id,receipt);
    this.state.prepare('UPDATE runtime_agent_binding SET receipt=? WHERE uid=? AND receipt IS NULL').run(JSON.stringify(receipt),uid);
  }
  private tools(id: string, work = this.support(id).inspect()!.run.payload.run, version = this.support(id).inspect()?.run.config.model.promptVersion): CommonTool[] {
    const controller = getConversationController(this.env,work.scope.controllerId);
    if (work.schemaVersion === 2) return [createClassificationTool(work,controller)] as unknown as CommonTool[];
    const read = (scope: ControlScope, runId: string) => controller.readAiRun(scope,runId);
    const tools: CommonTool[] = [createHandoffTool(work,controller)] as unknown as CommonTool[];
    if (version && isOutboundPromptVersion(version)) {
      tools.push(createBashTool(work,{ run: (scope,runId,command,signal) => discoverAiKnowledge(this.env,read,scope,runId,{command},signal) }) as unknown as CommonTool);
      tools.push(createReadTool(work,{ read: (scope,runId,input,signal) => readAiKnowledgeFile(this.env,read,scope,runId,input,signal) }) as unknown as CommonTool);
      tools.push(createProductInfoTool(work, version, { read: (scope,runId) => recordAiProductFact(this.env,scope,runId) }) as unknown as CommonTool);
      tools.push(createOrderInfoTool(work,{ read: (scope,runId) => recordAiOrderFact(this.env,scope,runId) }) as unknown as CommonTool);
      tools.push(createSendMessageTool(work,{ prepare: (scope,runId,input) => prepareAiMessage(this.env,read,scope,runId,input), wakeAiReply: (...args) => controller.wakeAiReply(...args), requestHandoff: (...args) => controller.requestHandoff(...args) }) as unknown as CommonTool);
      return tools;
    }
    return tools;
  }
  async tool(uid: string, name: string, value: unknown, taskId: string, signal?: AbortSignal) {
    try {
      const row = this.row(uid); if (row.kind !== 'support') throw new Error('AGENT_TOOL_UNAVAILABLE');
      const state = this.support(row.run_id).inspect();
      if (!state) throw new Error('AGENT_LEDGER_MISSING');
      if (state.closed) throw new Error('AGENT_AUTHORITY_REVOKED:closed');
      if (state.cancellation) throw new Error('AGENT_AUTHORITY_REVOKED:cancelled');
      if (Date.now() >= state.run.payload.run.deadlineAt) throw new Error('AGENT_AUTHORITY_REVOKED:deadline');
      const tool = this.tools(row.run_id).find(tool => tool.name === name); if (!tool) throw new Error(`AGENT_TOOL_UNAVAILABLE:${name}`);
      const result = await tool.run({ data: v.parse(tool.input,value) as never, signal, toolCallId: taskId,
        log: { info() {}, warn() {}, error() {} }, step: { do: async (_name, action) => action() } });
      const output = v.parse(tool.output,result.output);
      // Durable, content-free tool outcome: the only place a refused tool call is visible in D1.
      await this.auditTool(row.run_id, `${name}:${String((output as {status?:unknown}).status ?? 'ok')}`);
      return { ...result, output };
    } catch (error) {
      await this.auditTool(await this.runId(uid), `${name}:failed:${error instanceof Error ? error.message : 'unknown'}`);
      throw error;
    }
  }
  private async runId(uid: string) { try { const row = this.state.prepare('SELECT run_id FROM runtime_agent_binding WHERE uid=?').get(uid); return row ? String(row.run_id) : null; } catch { return null; } }
  private async auditTool(runId: string | null, outcome: string) {
    try {
      if (!runId) return;
      const support = this.support(runId).inspect();
      const scope = support?.run.payload.run.scope as ControlScope | undefined;
      if (!scope) return;
      await this.database.prepare(`INSERT INTO store_audit_event(id,request_id,organization_id,store_id,actor_user_id,action,outcome,created_at)
        VALUES(?,?,?,?,NULL,'ai.tool',?,?)`).bind(crypto.randomUUID(), runId, scope.organizationId, scope.storeId, outcome.slice(0, 120), Date.now()).run();
    } catch { /* diagnostics are best effort */ }
  }
  async provider(uid: string, input: string, init: { body: string; headers: Record<string,string> }, signal?: AbortSignal): Promise<Response> {
    const row = this.row(uid), definition = await this.describe(uid), body = JSON.parse(init.body) as Record<string,unknown>;
    const support=this.support(row.run_id).inspect();if(!support)throw new Error('AGENT_AUTHORITY_UNAVAILABLE');
    const config=support.run.config.model;
    let key:string|undefined,endpoint:string,providerHeaders:Record<string,string>={};
    if(config.provider==='openai-compatible'){
      if(definition.modelConnection?.baseUrl!==config.connection?.baseUrl||definition.modelId!==config.model
        ||new TextEncoder().encode(init.body).length+4096>config.maxInputTokens)throw new Error('AGENT_MODEL_UNSUPPORTED');
      const connection=await frozenCompanyProvider(this.env,config,support.run.payload.run.scope.organizationId,support.run.payload.run.scope.conversationId);
      key=connection.apiKey;endpoint=connection.endpoint;providerHeaders=connection.headers;
    } else {
      // Provider, base URL and key all come from the bundled pi-ai catalog.
      const match=findChatModel(config.provider,config.model);
      if(!match||definition.modelId!==config.model)throw new Error('AGENT_MODEL_UNSUPPORTED');
      endpoint=`${match.model.baseUrl.replace(/\/$/,'')}/chat/completions`;
      key=await resolveProviderKey(match.provider,this.env as unknown as Record<string,unknown>,signal??AbortSignal.timeout(5000));
      providerHeaders={};
    }
    if (!key?.trim() || input !== endpoint || body.model !== definition.modelId || body.stream !== true || (body.max_tokens ?? body.max_completion_tokens) !== definition.maxOutputTokens) throw new Error('AGENT_PROVIDER_REJECTED');
    if (!Array.isArray(body.messages)) throw new Error('AGENT_INPUT_REJECTED');
    const users = body.messages.filter((message: unknown) => !!message && typeof message === 'object' && (message as Record<string,unknown>).role === 'user') as { content: unknown }[];
    const content = users[0]?.content;
    const text = typeof content === 'string' ? content : Array.isArray(content) ? content.map(block => typeof block === 'object' && block && 'text' in block ? String(block.text) : '').join('') : null;
    if (users.length !== 1 || text !== definition.input) throw new Error('AGENT_INPUT_REJECTED');
    const names = Array.isArray(body.tools) ? body.tools.map(tool => typeof tool === 'object' && tool && 'function' in tool ? (tool.function as Record<string,unknown>).name : null) : [];
    if (names.length !== definition.tools.length || new Set(names).size !== names.length || names.some(name => !definition.tools.some(tool => tool.name === name))) throw new Error('AGENT_TOOLS_REJECTED');
    const state = this.support(row.run_id).inspect(); if (!state || state.closed) throw new Error('AGENT_AUTHORITY_UNAVAILABLE');
    // A scheduler can outrun the admitting request's receipt write. Only reread that original receipt.
    const receiptDeadline=Date.now()+3000;
    while(!await this.receipt(uid)&&Date.now()<receiptDeadline){signal?.throwIfAborted();await delay(20);}
    if(!await this.receipt(uid))throw new Error('AGENT_RECEIPT_UNCONFIRMED');
    const s = this.support(row.run_id).inspect()!;
    if (s.cancellation || Date.now() >= s.run.payload.run.deadlineAt || (isOutboundPromptVersion(s.run.config.model.promptVersion) && (this.env.AI_OUTBOUND_ENABLED !== 'true' || this.env.OUTBOUND_ENABLED !== 'true'))) throw new Error('AGENT_AUTHORITY_REVOKED');
    const sequence = this.support(row.run_id).begin();
    const transport = aiFetch({
      spend: () => { this.support(row.run_id).spend(sequence); },
      claim: async () => claimAiGeneration(this.database,aiRunReader(this.env),s.run.payload.run.scope,row.run_id,sequence),
      record: async evidence => {
        const current = this.support(row.run_id); current.record(sequence,evidence);
        if (evidence.complete && evidence.usageReported && evidence.usage) await settleAiGeneration(this.database,current.inspect()!.run.payload.run.scope,row.run_id,sequence,(await this.receipt(uid))!,evidence.usage);
      },
    },this.send,{ allowedTools: definition.tools.map(tool => tool.name), endpoint });
    const response = await transport(input,{ method: 'POST', body: init.body, headers: { ...init.headers, ...providerHeaders, authorization: `Bearer ${key}` }, signal });
    this.support(row.run_id).deliver(sequence);
    return response;
  }
  async metadata(uid: string, _text: string) {
    this.row(uid); return { support: { canSend: false, sent: false } };
  }
  async cancelSupport(scope: ControlScope, id: string) {
    const run = await readAiExecution(this.database,scope,id); if (!run || await aiRunReader(this.env)(scope,id)) throw new Error('AGENT_CANCEL_UNAVAILABLE');
    const ledger = this.support(id), state = ledger.inspect(); if (state && !matchingSupport(state,run)) throw new Error('AGENT_BINDING_CONFLICT'); ledger.prepare(run); ledger.cancel();
  }
  async closeSupport(scope: ControlScope, id: string, outcome: 'completed' | 'failed' | 'aborted' | null) {
    const run = await readAiExecution(this.database,scope,id), ledger = this.support(id), state = ledger.inspect();
    if (!run || !state || !matchingSupport(state,run) || JSON.stringify(state.receipt) !== JSON.stringify(run.receipt) || (outcome === null) !== (run.receipt === null)) throw new Error('AGENT_CLOSURE_UNCONFIRMED');
    const marker = ledger.close(); if (run.closure) return;
    await closeAiExecution(this.database,scope,id,outcome === null ? { ...marker,instanceId:run.instanceId,executionClosed:true,kind:'unstarted_closed',providerPermits:0 }
      : { ...marker,instanceId:run.instanceId,executionClosed:true,kind:'runtime_closed',providerPermits:run.generations.length,receipt:run.receipt,outcome });
  }
}
