import { readFileSync } from 'node:fs';
import { createClient } from '@supabase/supabase-js';

const env = Object.fromEntries(readFileSync('.env', 'utf8').split(/\r?\n/)
  .filter(line => /^[A-Z_]+=/.test(line)).map(line => {
    const i = line.indexOf('='); return [line.slice(0, i), line.slice(i + 1).trim()];
  }));
const client = createClient(env.SUPABASE_URL, env.SUPABASE_SERVICE_ROLE_KEY, { auth: { persistSession: false } });
const ids = ['20000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000002'];
for (const table of ['order_items', 'reviews']) {
  const { count, error } = await client.from(table).select('id', { head: true, count: 'exact' }).in('product_id', ids);
  if (error || count !== 0) throw new Error(`Cannot remove: ${table} has references or could not be checked.`);
}
for (const table of ['cart_items', 'product_variants', 'product_images']) {
  const { error } = await client.from(table).delete().in('product_id', ids);
  if (error) throw new Error(`${table}: ${error.message}`);
}
const { data, error } = await client.from('products').delete().in('id', ids).select('id');
if (error) throw new Error(`products: ${error.message}`);
console.log(`Removed ${data.length} old test products and their test cart/variant references.`);
