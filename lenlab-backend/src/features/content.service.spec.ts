import { it, expect } from 'vitest';
import { ContentService } from './content.service.js';
import { careFaq } from '../chatbot/guidance.js';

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
    order: async () => ({ data, error: null }),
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
