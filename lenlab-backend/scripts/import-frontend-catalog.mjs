// Import only frontend product fixtures. Existing rows are never overwritten.
import { readFileSync, existsSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { createClient } from '@supabase/supabase-js';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const env = Object.fromEntries(readFileSync('.env', 'utf8').split(/\r?\n/).filter(x => /^[A-Z_]+=/.test(x)).map(x => {
  const i = x.indexOf('='); return [x.slice(0, i), x.slice(i + 1).trim()];
}));
const client = createClient(env.SUPABASE_URL, env.SUPABASE_SERVICE_ROLE_KEY, { auth: { persistSession: false } });
const root = fileURLToPath(new URL('../../packages/lenlab_shared/', import.meta.url));
const source = readFileSync(resolve(root, 'lib/src/data/mock_product_catalog.dart'), 'utf8');
const textField = (block, name) => block.match(new RegExp(`\\b${name}:\\s*'((?:\\\\.|[^'])*)'`))?.[1];
const intField = (block, name) => Number(block.match(new RegExp(`\\b${name}:\\s*(\\d+)`))?.[1] ?? 0);
const idFor = (name) => {
  const hex = createHash('sha256').update(`lenlab-fixture:${name}`).digest('hex').slice(0, 32).split('');
  hex[12] = '4'; hex[16] = '8'; const s = hex.join('');
  return `${s.slice(0,8)}-${s.slice(8,12)}-${s.slice(12,16)}-${s.slice(16,20)}-${s.slice(20)}`;
};
const records = [...source.matchAll(/\bProduct\(\s*([\s\S]*?)\n\s*\),/g)].map(([, block]) => ({
  key: textField(block, 'id'), name: textField(block, 'name'), image: textField(block, 'image'),
  category: textField(block, 'category'), description: textField(block, 'description') ?? '',
  price: intField(block, 'price'), stock: intField(block, 'stock') || 45,
}));
if (records.length !== 16 || records.some(p => !p.key || !p.name || !p.image || !p.category || !p.price || !existsSync(resolve(root, 'assets/figma', p.image)))) {
  throw new Error('Fixture parsing or asset verification failed; no database changes made.');
}
async function insert(table, rows) {
  const { error } = await client.from(table).upsert(rows, { onConflict: 'id', ignoreDuplicates: true });
  if (error) throw new Error(`${table}: ${error.message}`);
}
const categories = [...new Set(records.map(p => p.category))].map(name => ({
  id: idFor(`category:${name}`), name, slug: `fixture-${idFor(`category:${name}`)}`,
}));
await insert('categories', categories);
await insert('products', records.map(p => ({
  id: idFor(`product:${p.key}`), category_id: idFor(`category:${p.category}`), name: p.name,
  slug: `fixture-${idFor(`product:${p.key}`)}`, description: p.description, price: p.price, type: 'physical', status: 'active',
})));
await insert('product_variants', records.map(p => ({
  id: idFor(`variant:${p.key}`), product_id: idFor(`product:${p.key}`), name: 'Tiêu chuẩn',
  sku: `FE-${idFor(`product:${p.key}`)}`, price: p.price, stock: p.stock,
})));
await insert('product_images', records.map(p => ({
  id: idFor(`image:${p.key}`), product_id: idFor(`product:${p.key}`), url: p.image, is_primary: true, sort_order: 0,
})));
console.log(`Imported or already present: ${records.length} product fixtures, ${categories.length} categories, variants and local asset references.`);
