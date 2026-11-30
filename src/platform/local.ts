/** Shared marker for installs that have no public HTTPS callback. */
export type LocalBindings = { DINGBELL_LOCAL_MODE?: string };

/** Desktop/local installs must never depend on an inbound Ozon webhook. */
export function localMode(env?: LocalBindings): boolean {
  return env?.DINGBELL_LOCAL_MODE === '1';
}
