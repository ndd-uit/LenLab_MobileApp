import { productCard } from './chatbot-context.js';
import { describe, expect, it } from 'vitest';
import { presentProductAnswer } from './chat.presenter.js';

describe('verified chat prose', () => {
  it('keeps ordinary non-product conversation', () => {
    expect(
      presentProductAnswer(
        { reply: 'Chào bạn!', productIds: [] },
        [],
        false,
        [],
      ).reply,
    ).toBe('Chào bạn!');
  });
  it('uses approved FAQ instead of invented shipping amounts', () => {
    const result = presentProductAnswer(
      { reply: 'Phí ship 1đ', productIds: [] },
      [],
      false,
      [{ question: 'Phí ship?', answer: 'Xem phí tại bước đặt hàng.' }],
    );
    expect(result.reply).toBe('Phí ship?\nXem phí tại bước đặt hàng.');
  });
  it('refuses unsupported numeric claims without inventing another amount', () => {
    expect(
      presentProductAnswer(
        { reply: 'Bạn còn nợ 500k', productIds: [] },
        [],
        false,
        [],
      ).reply,
    ).toContain('chưa có dữ liệu đã xác minh');
  });
});

it('keeps price comparisons without repeating advice for similar gifts', () => {
  const cards = ['hoa', 'dâu', 'cà rốt'].map((id, i) =>
    productCard({
      id,
      name: 'Móc khóa ' + id,
      product_variants: [{ name: id, price: 23000 + 6000 * i, stock: 1 }],
    }),
  );
  const result = presentProductAnswer(
    { mode: 'gift', productIds: cards.map((p) => p.id), reply: '' },
    cards,
    true,
    [],
  );
  expect(result.reply.match(/không cần đoán size/g)).toHaveLength(1);
  expect(result.reply).toContain('Giá cao hơn 6.000đ');
  expect(result.productIds).toEqual(['hoa', 'dâu', 'cà rốt']);
});
