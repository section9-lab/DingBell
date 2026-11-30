import assert from 'node:assert/strict';
import { test } from 'node:test';
import { readDegradation } from './degradation-api.ts';

const response = {
  companyId: 'company',
  snapshotAt: '2024-01-01T00:00:00.000Z',
  automation: { status: 'configuration_unavailable', newAiExecutions: false, onUnavailable: 'human_queue', runReservationMicros: null },
  manualHandling: { available: true, requiresCurrentAuthorization: true },
  syncCsvExport: { available: true, maxRows: 5000, maxBytes: 8388608, asyncObjectStorageAvailable: false },
  unknownSends: { automaticReplay: false, requiresOriginalEvidence: true },
  commercialBilling: { status: 'not_implemented' },
};

test('degradation client accepts the fail-closed fallback contract', async t => {
  t.mock.method(globalThis, 'fetch', async () => Response.json(response));
  assert.equal((await readDegradation('company')).automation.status, 'configuration_unavailable');
});

test('degradation client rejects invalid scope and unsafe unknown replay', async t => {
  const fetch = t.mock.method(globalThis, 'fetch', async () => Response.json({ ...response, unknownSends: { automaticReplay: true, requiresOriginalEvidence: false } }));
  assert.throws(() => readDegradation(''), { code: 'INVALID_REQUEST' });
  assert.equal(fetch.mock.callCount(), 0);
  await assert.rejects(readDegradation('company'), { code: 'INVALID_RESPONSE' });
});
