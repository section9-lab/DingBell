import assert from 'node:assert/strict';
import { test } from 'node:test';
import { nvidiaProvider } from './nvidia.ts';
import { legacyNemotron } from './model.ts';

/**
 * Guards the bundler name collision that crashed the Windows build: the wrapper
 * was exported as `nvidiaProvider` and the SDK exports the same identifier, so
 * one build bound the wrapper to itself and hit a stack overflow at import time.
 */
test('the NVIDIA catalog keeps the retained business model and never recurses', () => {
  const models = nvidiaProvider().getModels();
  assert.ok(models.length > 0);
  assert.ok(models.some(model => model.id === legacyNemotron.id));
  assert.equal(models.filter(model => model.id === legacyNemotron.id).length, 1);
});
