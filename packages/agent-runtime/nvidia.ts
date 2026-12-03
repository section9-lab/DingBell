import { nvidiaProvider as official } from '@earendil-works/pi-ai/providers/nvidia';
import { legacyNemotron } from './model.ts';
/**
 * The official NVIDIA catalog plus the retained business model identity.
 *
 * The exported name stays `nvidiaProvider` because the Vite alias points every SDK
 * import here, but the function identifier is unique: bundlers must not have two
 * functions with the same name in one chunk or they can bind the wrapper to itself.
 */
export function dingbellNvidiaProvider() { const base=official();return {...base,getModels:()=>{const models=base.getModels();return models.some(model=>model.id===legacyNemotron.id)?models:[...models,legacyNemotron];}};}
export { dingbellNvidiaProvider as nvidiaProvider };
