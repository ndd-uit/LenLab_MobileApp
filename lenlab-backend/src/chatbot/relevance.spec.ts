import { it, expect } from 'vitest';
import { careIntent } from './care-intent.js';
import { careFaq } from './guidance.js';
import { relevantIds } from './relevance.js';
import { catalogContext, normalized } from './chatbot-context.js';
import {
  matchesColor,
  mentionedKind,
  budgetRequest,
} from './shopping-fallback.js';
import { preferences, continuation } from './chat-memory.js';
import { presentProductAnswer } from './chat.presenter.js';

it.each([
  'Giờ mình có tối đa 70k, vẫn loại hàng vừa hỏi nhé',
  'Vẫn món đó nhưng mình có 70k, chọn được gì?',
])('keeps item on budget follow-up %s', (message) => {
  const history = [{ role: 'user' as const, text: 'mua khăn dưới 30k' }];
  expect(
    continuation(history, message, preferences(history, message))?.priced,
  ).toMatchObject({ query: 'khăn', maxPrice: 70000 });
});
it('resets the category with a strict new cap', () =>
  expect(
    budgetRequest('Thôi, mình chuyển sang túi dưới 100k nhé, shop có gì?'),
  ).toMatchObject({ query: 'túi', maxPrice: 99999 }));
it.each([
  ['áo hai túi trước', 'áo khoác len'],
  ['thỏ quàng khăn hồng', 'thú bông'],
  ['đan khăn sọc', 'sợi'],
])('recognizes the primary item %s', (q, kind) =>
  expect(mentionedKind(normalized(q))).toBe(kind),
);
it('uses descriptive colours only in the absence of an explicit variant colour', () => {
  expect(matchesColor('Túi móc màu nâu đất', null, 'kem')).toBe(true);
  expect(matchesColor('Túi móc màu nâu đất', 'Đen', 'kem')).toBe(false);
});
it('removes weaker matches but preserves comparisons', () => {
  const rows = catalogContext(
    ['Khăn len cashmere mùa thu', 'Khăn len Merino thủ công'].map(
      (name, id) => ({
        name,
        id: String(id),
        status: 'active',
        product_variants: [{ price: 50000, stock: 1 }],
      }),
    ),
  );
  expect(relevantIds('Tìm khăn cashmere', rows, ['1', '0'])).toEqual(['0']);
  expect(
    relevantIds('So sánh khăn cashmere và Merino', rows, ['1', '0']),
  ).toEqual(['1', '0']);
});
it.each([
  ['cat do len qua mua he', 'care-3'],
  ['do dau de doi non', 'care-9'],
  ['cai kep danh dau dau vong dung lam gi', 'care-14'],
  ['len bi xu co nen giat long ra k', 'care-4'],
])('recognizes %s', (q, id) =>
  expect(careIntent(q, careFaq)).toEqual(careFaq.find((x) => x.id === id)),
);
it('keeps mixed shopping queries out of care-only responses', () =>
  expect(
    careIntent('Tìm mua áo len và cách phơi áo', careFaq),
  ).toBeUndefined());
it('avoids promising repairs', () =>
  expect(
    presentProductAnswer(
      { reply: 'Shop nhận sửa miễn phí', productIds: [] },
      [],
      false,
      [],
    ).reply,
  ).toContain('Trung tâm hỗ trợ'));
