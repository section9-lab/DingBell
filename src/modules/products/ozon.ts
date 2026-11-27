import { isOzonImageHost } from '../../shared/ozon-image.ts';
import { type Credentials, OzonReadError, readOzonJSON } from '../ozon/read.ts';
export { OzonReadError };
export interface OzonProductListItem {
  id: string;
  offerId: string;
  sku: string | null;
  archived: boolean | null;
  hasFboStocks: boolean | null;
  hasFbsStocks: boolean | null;
}
export interface OzonProductDetails {
  id: string;
  offerId: string;
  name: string | null;
  sku: string | null;
  sources: { sku: string; source: string }[];
  price: string | null;
  currency: string | null;
  archived: boolean | null;
  createdAt: string | null;
  primaryImage: string | null;
  images: string[];
  /** Platform model identifier grouping color/size variants; absent when the item is not merged. */
  modelId: string | null;
  /** Stock per fulfilment source. null means the provider did not report stock at all. */
  stock: { hasStock: boolean | null; items: { source: string; sku: string; present: number; reserved: number }[] } | null;
}
const decimalId = /^(0|[1-9][0-9]{0,39})$/;
function invalid(): never {
  throw new OzonReadError('invalid_response');
}
function object(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) invalid();
  return value as Record<string, unknown>;
}
function text(value: unknown, maximum = 256): string {
  if (typeof value !== 'string' || !value || value.length > maximum) invalid();
  return value;
}
function optionalText(value: unknown, maximum = 256): string | null { return value === undefined || value === null || value === '' ? null : text(value, maximum); }
function id(value: unknown): string {
  const result = text(value, 40);
  if (!decimalId.test(result)) invalid();
  return result;
}
function optionalId(value: unknown): string | null {
  return value === undefined || value === null || value === '' ? null : id(value);
}
function optionalBoolean(value: unknown): boolean | null {
  if (value === undefined || value === null) return null;
  if (typeof value !== 'boolean') invalid();
  return value;
}
function price(value: unknown): string | null {
  if (value === undefined || value === null || value === '') return null;
  if (typeof value !== 'string' || value.length > 128 || !/^[0-9]+(?:\.[0-9]+)?$/.test(value))
    invalid();
  return value;
}
function currency(value: unknown): string | null {
  if (value === undefined || value === null || value === '') return null;
  if (typeof value !== 'string' || !/^[A-Z]{3}$/.test(value)) invalid();
  return value;
}
/** Ozon reports stock and model counts as signed 32-bit integers, never as strings or fractions. */
function quantity(value: unknown): number {
  if (typeof value !== 'number' || !Number.isSafeInteger(value) || value < 0 || value > 2_147_483_647) invalid();
  return value;
}
const maximumStockSources = 100;
/** Stock quantities are per fulfilment source; a repeated key would make the stored number ambiguous. */
function stock(value: unknown): OzonProductDetails['stock'] {
  if (value === undefined || value === null) return null;
  const row = object(value), items = row.stocks ?? [];
  if (!Array.isArray(items) || items.length > maximumStockSources) invalid();
  const parsed = items.map((entry) => {
    const item = object(entry);
    return {
      source: text(item.source, 64),
      sku: id(item.sku),
      present: quantity(item.present),
      reserved: quantity(item.reserved),
    };
  });
  if (new Set(parsed.map((item) => `${item.source}:${item.sku}`)).size !== parsed.length) invalid();
  return { hasStock: optionalBoolean(row.has_stock), items: parsed };
}
/** The model is only reported for merged variants; count counts the response, not the model. */
function model(value: unknown): string | null {
  if (value === undefined || value === null) return null;
  const row = object(value);
  if (row.count !== undefined && row.count !== null) quantity(row.count);
  return optionalId(row.model_id);
}
// Ozon reports the marketplace creation date ("上架时间") as an ISO 8601 instant,
// often with fractional seconds and always in UTC ("...Z").
function timestamp(value: unknown): string | null {
  if (value === undefined || value === null || value === '') return null;
  if (
    typeof value !== 'string' ||
    value.length > 64 ||
    !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$/.test(value) ||
    Number.isNaN(Date.parse(value))
  )
    invalid();
  return value;
}
function image(value: unknown): string {
  if (typeof value !== 'string' || !value || value.length > 2048) invalid();
  try {
    const url = new URL(value);
    if (
      url.protocol !== 'https:' ||
      url.username ||
      url.password ||
      url.port ||
      url.hash ||
      !isOzonImageHost(url.hostname)
    )
      invalid();
  } catch {
    invalid();
  }
  return value;
}
function imageEntry(value: unknown): string {
  if (typeof value === 'string') return image(value);
  if (value && typeof value === 'object' && !Array.isArray(value)) {
    const row = value as Record<string, unknown>;
    const candidate =
      typeof row.file_name === 'string'
        ? row.file_name
        : typeof row.url === 'string'
          ? row.url
          : null;
    if (candidate) return image(candidate);
  }
  return invalid();
}
/** Ozon may return a single URL string or an array of URLs/objects depending on the product and endpoint version. */
function imageList(value: unknown): string[] {
  if (value === undefined || value === null) return [];
  if (typeof value === 'string') return [image(value)];
  if (!Array.isArray(value) || value.length > 20) invalid();
  return value.map(imageEntry);
}

/** lastId and reportedTotal are provider observations, not a complete catalog snapshot. */
export async function listOzonProducts(
  credentials: Credentials,
  options: { lastId?: string; limit?: number; productIds?: readonly string[] } = {},
  fetcher: typeof fetch = fetch,
  signal?: AbortSignal,
): Promise<{ items: OzonProductListItem[]; lastId: string; reportedTotal: number }> {
  // The application budget is 100; the documented provider maximum is 1000.
  const size = options.limit === undefined ? (options.productIds?.length ?? 50) : options.limit,
    previous = options.lastId === undefined ? '' : options.lastId;
  if (
    !Number.isSafeInteger(size) ||
    size < 1 ||
    size > 100 ||
    typeof previous !== 'string' ||
    previous.length > 4096
  )
    throw new OzonReadError('invalid_request');
  const requested = options.productIds;
  if (
    requested &&
    (!Array.isArray(requested) ||
      !requested.length ||
      requested.length > 100 ||
      new Set(requested).size !== requested.length ||
      requested.some((value) => typeof value !== 'string' || !decimalId.test(value)))
  )
    throw new OzonReadError('invalid_request');
  const value = object(
    (
      await readOzonJSON(
        credentials,
        '/v3/product/list',
        JSON.stringify({
          filter: { visibility: 'ALL', ...(requested ? { product_id: requested } : {}) },
          last_id: previous,
          limit: size,
        }),
        fetcher,
        signal,
      )
    ).result,
  );
  if (
    !Array.isArray(value.items) ||
    value.items.length > size ||
    typeof value.last_id !== 'string' ||
    value.last_id.length > 4096 ||
    typeof value.total !== 'number' ||
    !Number.isSafeInteger(value.total) ||
    value.total < 0
  )
    invalid();
  // A short page/changed total cannot prove completion. Empty pages are returned as observed.
  if (!requested && value.items.length && (!value.last_id || value.last_id === previous)) invalid();
  const items = value.items.map((item) => {
    const row = object(item);
    return {
      id: id(row.product_id),
      offerId: text(row.offer_id),
      sku: optionalId(row.sku),
      archived: optionalBoolean(row.archived),
      hasFboStocks: optionalBoolean(row.has_fbo_stocks),
      hasFbsStocks: optionalBoolean(row.has_fbs_stocks),
    };
  });
  if (requested && items.some((item) => !requested.includes(item.id))) invalid();
  return { items, lastId: value.last_id, reportedTotal: value.total };
}

/** Missing items remain missing: the caller must not infer deletion or publish knowledge. */
export async function readOzonProductDetails(
  credentials: Credentials,
  options: { productIds: readonly string[] },
  fetcher: typeof fetch = fetch,
  signal?: AbortSignal,
): Promise<{ items: OzonProductDetails[] }> {
  const requested = options.productIds;
  if (
    !Array.isArray(requested) ||
    !requested.length ||
    requested.length > 100 ||
    requested.some((value) => typeof value !== 'string' || !decimalId.test(value)) ||
    new Set(requested).size !== requested.length
  )
    throw new OzonReadError('invalid_request');
  const value = await readOzonJSON(
    credentials,
    '/v3/product/info/list',
    JSON.stringify({ product_id: requested }),
    fetcher,
    signal,
  );
  if (!Array.isArray(value.items) || value.items.length > requested.length) invalid();
  const seen = new Set<string>();
  const items = value.items.map((item) => {
    const row = object(item),
      productId = id(row.id);
    if (!requested.includes(productId) || seen.has(productId)) invalid();
    seen.add(productId);
    const sources = row.sources ?? [];
    if (!Array.isArray(sources)) invalid();
    const primary = imageList(row.primary_image),
      images = imageList(row.images),
      colors = imageList(row.color_image),
      all = [...new Set([...primary, ...images, ...colors])].slice(0, 20);
    return {
      id: productId,
      offerId: text(row.offer_id),
      name: optionalText(row.name, 4096),
      sku: optionalId(row.sku),
      sources: sources.map((item) => {
        const source = object(item);
        return { sku: id(source.sku), source: text(source.source) };
      }),
      price: price(row.price),
      currency: currency(row.currency_code),
      archived: optionalBoolean(row.is_archived),
      createdAt: timestamp(row.created_at),
      primaryImage: primary[0] ?? images[0] ?? colors[0] ?? null,
      images: all,
      modelId: model(row.model_info),
      stock: stock(row.stocks),
    };
  });
  return { items };
}
