import { it, expect } from 'vitest';
import { ContentService } from './content.service.js';
import { careFaq } from '../chatbot/guidance.js';

it('updates outdated checkout instructions without editing published data', async () => {
  const old = Object.freeze({
    id: 'pay',
    category: 'payments',
    question: 'Đã chuyển khoản?',
    answer: 'Mở chi tiết đơn và chọn Kiểm tra thanh toán.',
  });
  const query = {
    select: () => query,
    eq: () => query,
    order: () => query,
    range: () => query,
    abortSignal: async () => ({
      data: [{ ...old, is_active: true }],
      error: null,
    }),
  };
  const service = new ContentService({ client: { from: () => query } } as any);
  const [row] = await service.faq('Đơn hàng của tôi');
  expect(row.id).toBe('pay');
  expect(row.answer).not.toContain('Kiểm tra thanh toán');
  expect(old.answer).toContain('Kiểm tra thanh toán');
});
it('preserves published answers, supports filtering and never exposes internal tags', async () => {
  const published = {
    id: 'custom',
    category: 'products',
    question: careFaq[0].question,
    answer: 'Theo nhãn riêng của sản phẩm.',
  };
  const data = Object.freeze([Object.freeze(published)]);
  const query = {
    select: () => query,
    eq: () => query,
    order: () => query,
    range: () => query,
    abortSignal: async () => ({
      data: data.map((row) => ({ ...row, is_active: true })),
      error: null,
    }),
  };
  const service = new ContentService({ client: { from: () => query } } as any);
  const rows = await service.faq();
  expect(rows[0]).toEqual(published);
  expect(rows).toHaveLength(careFaq.length);
  expect(new Set(rows.map((r) => r.id)).size).toBe(rows.length);
  expect(rows.some((r) => 'keywords' in r)).toBe(false);
  expect(await service.faq('LÔ NHUỘM')).toEqual(
    rows.filter((r) => r.question.includes('lệch tông')),
  );
  expect(data).toHaveLength(1);
});
