import { expect, it, vi } from 'vitest';
import { ChatTools } from './chat.tools.js';
const base = {
  kind: 'product' as const,
  title: 'Khăn',
  source_id: 'scarf',
  body: 'Khăn',
  fingerprint: '1',
  similarity: 0.83,
};
it('resolves semantic matches against live options and removes sold, hidden and expensive variants', async () => {
  const products = vi.fn(async () => [
    {
      id: 'scarf',
      name: 'Khăn',
      status: 'active',
      product_variants: [
        { price: 45000, stock: 2 },
        { price: 60000, stock: 1 },
        { price: 1000, stock: 0 },
      ],
    },
    {
      id: 'hidden',
      name: 'Hidden',
      status: 'inactive',
      product_variants: [{ price: 40000, stock: 1 }],
    },
  ]);
  const tools = new ChatTools({
    products,
    searchProducts: async () => [],
  } as any);
  const result = await tools.execute(
    { name: 'searchProducts', args: { query: 'giữ ấm', maxPrice: 50000 } },
    [],
    undefined,
    [base, { ...base, source_id: 'hidden' }],
  );
  expect(
    result.products.map((p) => [p.id, p.minPriceVnd, p.maxPriceVnd]),
  ).toEqual([['scarf', 45000, 45000]]);
});
it('returns the current approved FAQ, never stale index text', async () => {
  const result = await new ChatTools({} as any).execute(
    { name: 'lookupFaq', args: { query: 'đổi ý' } },
    [{ question: 'Trả sản phẩm?', answer: 'Mới' }],
    undefined,
    [{ ...base, kind: 'faq', title: 'Trả sản phẩm?', body: 'Cũ' }],
  );
  expect(result.faq?.[0]?.answer).toBe('Mới');
});
