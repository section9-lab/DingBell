import * as v from 'valibot';

export type DegradationView = {
  companyId: string;
  snapshotAt: string;
  automation: {
    status: 'available' | 'disabled' | 'configuration_unavailable';
    newAiExecutions: boolean;
    onUnavailable: 'human_queue';
    runReservationMicros: number | null;
  };
  manualHandling: { available: true; requiresCurrentAuthorization: true };
  syncCsvExport: { available: true; maxRows: 5000; maxBytes: 8388608; asyncObjectStorageAvailable: false };
  unknownSends: { automaticReplay: false; requiresOriginalEvidence: true };
  commercialBilling: { status: 'not_implemented' };
};

const count = v.pipe(v.number(), v.safeInteger(), v.minValue(0));

export const degradationViewSchema = v.strictObject({
  companyId: v.string(),
  snapshotAt: v.pipe(v.string(), v.isoTimestamp()),
  automation: v.strictObject({
    status: v.picklist(['available', 'disabled', 'configuration_unavailable']),
    newAiExecutions: v.boolean(),
    onUnavailable: v.literal('human_queue'),
    runReservationMicros: v.nullable(count),
  }),
  manualHandling: v.strictObject({ available: v.literal(true), requiresCurrentAuthorization: v.literal(true) }),
  syncCsvExport: v.strictObject({ available: v.literal(true), maxRows: v.literal(5000), maxBytes: v.literal(8388608), asyncObjectStorageAvailable: v.literal(false) }),
  unknownSends: v.strictObject({ automaticReplay: v.literal(false), requiresOriginalEvidence: v.literal(true) }),
  commercialBilling: v.strictObject({ status: v.literal('not_implemented') }),
});
