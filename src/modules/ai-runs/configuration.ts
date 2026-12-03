import {freezeAiConfig} from './storage.ts';
import {validateSupportModel} from './policy.ts';
import type {SupportBindings} from './execution.ts';
import type {AiConfiguration} from '../../shared/ai-configuration.ts';
import {isOutboundPromptVersion} from '../../shared/ai-versions.ts';

export function parseSupportConfiguration(value:unknown){
 const cost=freezeAiConfig(value);validateSupportModel(cost.config.model);return cost;
}
/** Deployment metadata only: inspecting configuration grants no execution or spending permission. */
export function supportConfigurationView(env:SupportBindings):AiConfiguration{
 const base={modelConfigured:!!env.AGENT_RUNTIME&&!!env.CONVERSATION_CONTROLLER};
 try{
  const raw=env.AI_RECEPTION_CONFIG_JSON;if(!raw||raw.length>32768)throw new Error('SUPPORT_CONFIG_MISSING');
  const cost=parseSupportConfiguration(JSON.parse(raw)),enabled=base.modelConfigured&&(!isOutboundPromptVersion(cost.config.model.promptVersion)||env.AI_OUTBOUND_ENABLED==='true'&&env.OUTBOUND_ENABLED==='true');
  return {...base,enabled,pricesConfigured:true,model:cost.config.model.model,maxGenerations:cost.config.maxGenerations,perGenerationMicros:cost.per,runReservationMicros:cost.total};
 }catch{return {...base,enabled:false,pricesConfigured:false,model:null,maxGenerations:null,perGenerationMicros:null,runReservationMicros:null};}
}
