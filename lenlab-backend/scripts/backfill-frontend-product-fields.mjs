// Run after database/002_frontend_fields.sql. Only fills absent imported fixture fields.
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createClient } from '@supabase/supabase-js';

const env = Object.fromEntries(readFileSync('.env', 'utf8').split(/\r?\n/)
  .filter(line => /^[A-Z_]+=/.test(line)).map(line => {
    const i = line.indexOf('='); return [line.slice(0, i), line.slice(i + 1).trim()];
  }));
const db = createClient(env.SUPABASE_URL, env.SUPABASE_SERVICE_ROLE_KEY, { auth: { persistSession: false } });
const sharedRoot = fileURLToPath(new URL('../../packages/lenlab_shared/', import.meta.url));
const source = readFileSync(resolve(sharedRoot, 'lib/src/data/mock_product_catalog.dart'), 'utf8');
const text = (b, name) => b.match(new RegExp(`\\b${name}:\\s*'((?:\\\\.|[^'])*)'`))?.[1];
const idFor = (name) => {
  const h = createHash('sha256').update(`lenlab-fixture:${name}`).digest('hex').slice(0, 32).split('');
  h[12] = '4'; h[16] = '8'; const s = h.join('');
  return `${s.slice(0,8)}-${s.slice(8,12)}-${s.slice(12,16)}-${s.slice(16,20)}-${s.slice(20)}`;
};
const records = [...source.matchAll(/\bProduct\(\s*([\s\S]*?)\n\s*\),/g)].map(([, block]) => ({
  key: text(block, 'id'), detail: text(block, 'detail'), sku: text(block, 'sku'),
  oldPrice: Number(block.match(/\boldPrice:\s*(\d+)/)?.[1] ?? 0),
}));
if (records.length !== 16 || records.some(p => !p.key)) throw new Error('Invalid fixture source; no changes made.');
for (const p of records) {
  const productId = idFor(`product:${p.key}`);
  if (p.detail) {
    const { error } = await db.from('products').update({ detail: p.detail }).eq('id', productId).eq('detail', '');
    if (error) throw new Error(`product detail: ${error.message}`);
  }
  if (p.oldPrice) {
    const { error } = await db.from('products').update({ old_price: p.oldPrice }).eq('id', productId).is('old_price', null);
    if (error) throw new Error(`old price: ${error.message}`);
  }
  if (p.sku) {
    const { error } = await db.from('product_variants').update({ sku: p.sku })
      .eq('id', idFor(`variant:${p.key}`)).eq('sku', `FE-${productId}`);
    if (error) throw new Error(`SKU: ${error.message}`);
  }
}
console.log('Backfilled missing fields for frontend product fixtures.');
