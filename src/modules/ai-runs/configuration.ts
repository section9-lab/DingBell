import {legacyNemotron} from '../../../packages/agent-runtime/model.ts';
import {freezeAiConfig} from './storage.ts';
import {SUPPORT_BASE_URL,SUPPORT_MODEL_TEMPLATE_ID,validateSupportModel} from './policy.ts';
import type {SupportBindings} from './execution.ts';
import type {AiConfiguration} from '../../shared/ai-configuration.ts';
import {isOutboundPromptVersion} from '../../shared/ai-versions.ts';

// The support template is the pinned legacy identity; the SDK catalog is not required here.
const model=legacyNemotron.id===SUPPORT_MODEL_TEMPLATE_ID?legacyNemotron:undefined;
export function parseSupportConfiguration(value:unknown){
 if(!model||model.baseUrl!==SUPPORT_BASE_URL)throw new Error('SUPPORT_MODEL_UNAVAILABLE');
 const cost=freezeAiConfig(value);validateSupportModel(cost.config.model,model.contextWindow);return cost;
}
/** Deployment metadata only: inspecting configuration grants no execution or spending permission. */
export function supportConfigurationView(env:SupportBindings):AiConfiguration{
 const base={modelConfigured:!!env.NVAPI_KEY?.trim()&&!!env.AGENT_RUNTIME&&!!env.CONVERSATION_CONTROLLER};
 try{
  const raw=env.AI_RECEPTION_CONFIG_JSON;if(!raw||raw.length>32768)throw new Error('SUPPORT_CONFIG_MISSING');
  const cost=parseSupportConfiguration(JSON.parse(raw)),enabled=base.modelConfigured&&(!isOutboundPromptVersion(cost.config.model.promptVersion)||env.AI_OUTBOUND_ENABLED==='true'&&env.OUTBOUND_ENABLED==='true');
  return {...base,enabled,pricesConfigured:true,model:cost.config.model.model,maxGenerations:cost.config.maxGenerations,perGenerationMicros:cost.per,runReservationMicros:cost.total};
 }catch{return {...base,enabled:false,pricesConfigured:false,model:null,maxGenerations:null,perGenerationMicros:null,runReservationMicros:null};}
}
