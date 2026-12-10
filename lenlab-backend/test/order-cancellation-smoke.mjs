// Local API + configured Supabase integration check. Fixtures are removed in finally.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import jwt from 'jsonwebtoken';
import { createClient } from '@supabase/supabase-js';

const db = createClient(process.env.SUPABASE_URL, process.env.SUPABASE_SERVICE_ROLE_KEY,
  { auth: { persistSession: false } });
const owner = randomUUID(), other = randomUUID(), admin = randomUUID();
const first = randomUUID(), second = randomUUID(), paid = randomUUID();
const ids = [first, second, paid];
const base = 'http://127.0.0.1:3002/api';
let checks = 0;
function ok(result) { if (result.error) throw new Error(result.error.message); return result.data; }
const token = id => jwt.sign({ sub: id }, process.env.JWT_SECRET, { expiresIn: '5m' });
async function request(id, path, method = 'POST', body, expected = 201) {
  const response = await fetch(base + path, {
    method, headers: { Authorization: `Bearer ${token(id)}`, 'Content-Type': 'application/json' },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  const data = await response.json();
  assert.equal(response.status, expected, `Unexpected status for ${method} ${path}`);
  checks++;
  return data;
}
try {
  ok(await db.from('users').insert([owner, other, admin].map(id => ({
    id, email: `${id}@example.test`, full_name: 'Cancellation smoke fixture',
    role: id === admin ? 'admin' : 'customer', status: 'active',
  }))));
  ok(await db.from('orders').insert(ids.map(id => ({
    id, user_id: owner, order_code: `TEST-${id}`, display_code: `TEST-${id}`,
    recipient_name: 'Test', phone: '0000000000', address: 'Test',
    subtotal: 10000, shipping_fee: 0, total_amount: 10000, inventory_reserved: false,
    payment_method: id === paid ? 'bankTransfer' : 'cod',
    payment_status: id === paid ? 'confirmed' : 'cod', status: 'pending',
  }))));
  await request(other, `/orders/${first}/cancel`, 'POST', undefined, 400);
  const cancelled = await request(owner, `/orders/${first}/cancel`);
  assert.equal(cancelled.status, 'cancelled');
  assert.equal(cancelled.user_id, owner);
  await request(owner, `/orders/${first}/cancel`, 'POST', undefined, 400);
  await request(owner, `/orders/${paid}/cancel`, 'POST', undefined, 400);
  const body = { status: 'cancelled', expectedStatus: 'pending' };
  await request(owner, `/admin/erp/orders/${second}/status`, 'PATCH', body, 403);
  await request(admin, `/admin/erp/orders/${paid}/status`, 'PATCH', body, 400);
  const adminCancelled = await request(admin, `/admin/erp/orders/${second}/status`, 'PATCH', body, 200);
  assert.equal(adminCancelled.status, 'cancelled');
  await request(admin, `/admin/erp/orders/${second}/status`, 'PATCH', body, 400);
  const detail = await request(owner, `/orders/${second}`, 'GET', undefined, 200);
  assert.equal(detail.status, 'cancelled');
  assert.equal(detail.cancel_reason, 'Quản trị viên hủy đơn');
  console.log(`PASS: ${checks} local HTTP owner/admin/payment/duplicate/history checks`);
} finally {
  ok(await db.from('erp_audit').delete().in('entity_id', ids));
  ok(await db.from('order_items').delete().in('order_id', ids));
  ok(await db.from('orders').delete().in('id', ids));
  ok(await db.from('users').delete().in('id', [owner, other, admin]));
  const remaining = ok(await db.from('users').select('id').in('id', [owner, other, admin]));
  assert.equal(remaining.length, 0);
  console.log('PASS: temporary users/orders cleaned up');
}
