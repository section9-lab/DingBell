import { builtinProviders } from '@earendil-works/pi-ai/providers/all';
import type { ApiKeyAuth, Model, Provider } from '@earendil-works/pi-ai';

/**
 * Everything provider-specific comes from the bundled pi-ai catalog. DingBell keeps
 * no model ids, base URLs or provider lists of its own: a deployment names a
 * provider and model, and these helpers resolve the rest from the SDK.
 */
let cached: readonly Provider[] | undefined;

function providers(): readonly Provider[] {
  return cached ??= builtinProviders();
}

export function builtinProvider(id: string): Provider | undefined {
  return providers().find(provider => provider.id === id);
}

export type ChatModelMatch = { provider: Provider; model: Model<'openai-completions'> };

export function findChatModel(providerId: string | undefined, modelId: string): ChatModelMatch | undefined {
  const candidates = providerId ? [builtinProvider(providerId)] : providers();
  for (const provider of candidates) {
    if (!provider) continue;
    const model = provider.getModels().find(entry => entry.id === modelId && entry.api === 'openai-completions');
    if (model) return { provider, model: model as Model<'openai-completions'> };
  }
  return undefined;
}

/** Resolves the provider's own api-key auth from deployment variables, using the SDK's env var names. */
export async function resolveProviderKey(provider: Provider, env: Record<string, unknown>, signal: AbortSignal): Promise<string | undefined> {
  const auth: ApiKeyAuth | undefined = provider.auth.apiKey;
  if (!auth) return undefined;
  try {
    const result = await auth.resolve({ ctx: { env: async name => { const value = env[name]; return typeof value === 'string' && value.trim() ? value : undefined; }, fileExists: async () => false }, signal });
    return result?.auth.apiKey || undefined;
  } catch {
    return undefined;
  }
}
