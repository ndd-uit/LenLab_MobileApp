import { guidance } from './guidance.js';
import { deliveredCount } from '../products/delivered-sales.js';
export interface ChatTurn {
  role: 'user' | 'model';
  text: string;
}

export const adviceModes = [
  'gift',
  'style',
  'recommend',
  'compare',
  'alternative',
  'detail',
  'clarify',
] as const;
export const questions = [
  'recipient',
  'budget',
  'style',
  'color',
  'occasion',
  'category',
  'none',
] as const;

export interface ChatAnswer {
  mode?: (typeof adviceModes)[number];
  ask?: (typeof questions)[number];
  reply: string;
  productIds: string[];
}

export type ChatProductCard = ReturnType<typeof productCard>;
export interface ChatResponse {
  resolution?: 'faq' | 'catalog' | 'gemini' | 'fallback' | 'unavailable';
  reply: string;
  products: ChatProductCard[];
  sender: 'bot';
  source: 'faq' | 'gemini';
  timestamp: string;
  messages: Array<{
    id: string;
    sender_type: 'user' | 'bot';
    content: string;
    product_ids: string[];
    created_at: string;
    products: ChatProductCard[];
  }>;
}

export const chatProductFields =
  'id,name,description,status,type,avg_rating,categories(name),product_variants(name,price,old_price,stock,color,size,is_sellable),product_images(id,url,is_primary,sort_order)';

export function normalized(value: string): string {
  return value
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/đ/g, 'd')
    .replace(/[^a-z0-9]+/g, ' ')
    .trim();
}

/** Whole phrases only: a keyword "giá" must not match "giao hàng". */
export function faqMatch(message: string, rows: any[]) {
  const text = normalized(message);
  const exact = rows.find((row) => normalized(row.question) === text);
  if (exact) return exact;
  const candidates = rows.flatMap((row) =>
    (Array.isArray(row.keywords) ? row.keywords : [])
      .filter((keyword: unknown) => typeof keyword === 'string')
      .map((keyword: string) => ({ row, phrase: normalized(keyword) }))
      .filter(
        ({ phrase }: { phrase: string }) =>
          phrase && ` ${text} `.includes(` ${phrase} `),
      ),
  );
  return candidates.sort((a, b) => b.phrase.length - a.phrase.length)[0]?.row;
}

function options(row: any) {
  return (
    Array.isArray(row.product_variants) ? row.product_variants : []
  ).filter(
    (v: any) =>
      v.is_sellable !== false &&
      v.price != null &&
      v.stock != null &&
      Number.isFinite(Number(v.price)) &&
      Number(v.price) >= 0 &&
      Number.isInteger(Number(v.stock)) &&
      Number(v.stock) > 0,
  );
}

export function saleable(row: any): boolean {
  return (
    row.status === 'active' &&
    (row.type === 'physical' || row.type == null) &&
    options(row).length > 0
  );
}

/** Only public, current fields go to Gemini. Base price can be stale; use variants. */
export function catalogContext(rows: any[]) {
  return rows.filter(saleable).map((row) => {
    const available = options(row);
    const prices = available.map((v: any) => Number(v.price));
    return {
      id: row.id,
      name: String(row.name).slice(0, 255),
      category: row.categories?.name ?? null,
      advice: guidance.get(row.name),
      description: String(row.description ?? '')
        .replace(/<[^>]*>/g, ' ')
        .slice(0, 300),
      minPriceVnd: Math.min(...prices),
      maxPriceVnd: Math.max(...prices),
      options: available.slice(0, 8).map((v: any) => ({
        name: String(v.name).slice(0, 255),
        ...(v.color ? { color: v.color } : {}),
        ...(v.size ? { size: v.size } : {}),
        priceVnd: Number(v.price),
        stock: Number(v.stock),
      })),
      optionsTruncated: available.length > 8,
    };
  });
}

/** Model output never supplies a product URL, price, or image to the client. */
export function productCard(row: any) {
  const available = options(row);
  const prices = available.map((v: any) => Number(v.price));
  const images = [...(row.product_images ?? [])].sort(
    (a, b) =>
      Number(b.is_primary === true) - Number(a.is_primary === true) ||
      Number(a.sort_order ?? 0) - Number(b.sort_order ?? 0) ||
      String(a.id).localeCompare(String(b.id)),
  );
  return {
    id: row.id,
    name: row.name,
    image: images[0]?.url ?? '',
    price: Math.min(...prices),
    maxPrice: Math.max(...prices),
    avgRating: Number(row.avg_rating ?? 0),
    deliveredCount: deliveredCount(row.sales),
    category: row.categories?.name ?? '',
    variants: available.map((v: any) => ({
      name: v.name,
      color: v.color ?? null,
      size: v.size ?? null,
      price: Number(v.price),
      ...(v.old_price > v.price ? { oldPrice: Number(v.old_price) } : {}),
      stock: Number(v.stock),
    })),
  };
}

export function parseAnswer(raw: string, allowedIds: string[]): ChatAnswer {
  const parsed = JSON.parse(raw);
  if (
    typeof parsed.reply !== 'string' ||
    !parsed.reply.trim() ||
    parsed.reply.length > 6000 ||
    !Array.isArray(parsed.productIds)
  )
    throw new Error('Invalid chatbot answer');
  const allowed = new Set(allowedIds);
  return {
    reply: parsed.reply.trim(),
    ...(adviceModes.includes(parsed.mode) ? { mode: parsed.mode } : {}),
    ...(questions.includes(parsed.ask) ? { ask: parsed.ask } : {}),
    productIds: [
      ...new Set<string>(
        parsed.productIds.filter(
          (id: unknown) => typeof id === 'string' && allowed.has(id),
        ),
      ),
    ].slice(0, 3),
  };
}
