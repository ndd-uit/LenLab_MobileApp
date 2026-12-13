import { expect, it } from 'vitest';
import { catalogAdvice } from './catalog-advisor.js';
import { productCard, type ChatTurn } from './chatbot-context.js';
import { groundedIntro } from './chat.presenter.js';
import { careIntent } from './care-intent.js';
import { supportIntent } from './support-intent.js';
import { careFaq } from './guidance.js';
import type { ChatRepository } from './chat.repository.js';

function variant(
  color: string | null,
  size: string | null,
  price: number,
  stock = 7,
) {
  return {
    name: [color, size].filter(Boolean).join(' · '),
    color,
    size,
    price,
    stock,
  };
}
const rows = [
  {
    name: 'Áo khoác len',
    product_variants: [
      variant('Kem', 'M', 150000),
      variant('Kem', 'L', 175000),
      variant('Xanh sage', 'M', 190000),
      variant('Xanh sage', 'L', 200000, 0),
    ],
  },
  {
    name: 'Túi rút',
    product_variants: [
      variant('Tím lilac', null, 105000),
      variant('Hồng phấn', null, 84000),
    ],
  },
  {
    name: 'Mũ vành tròn',
    product_variants: [variant('Caramel', '57–59 cm', 200000)],
  },
  { name: 'Kim móc', product_variants: [variant(null, '3,5 mm', 19000)] },
  {
    name: 'Sợi milk cotton 40 g',
    product_variants: [variant('Hồng phấn', null, 13000, 4)],
  },
  {
    name: 'Áo len cổ lọ',
    product_variants: [
      variant('Đen', 'M', 135000),
      variant('Trắng', 'L', 145000),
    ],
  },
].map((p, i) => ({ ...p, status: 'active', id: String(i) }));
const repo = {
  searchProducts: (q: string) =>
    rows.filter((p) => p.name.toLowerCase().includes(q)),
  cards: (ids: string[]) =>
    rows.filter((p) => ids.includes(p.id)).map(productCard),
} as unknown as ChatRepository;
const ask = (message: string, ...previous: string[]) =>
  catalogAdvice(
    repo,
    previous.map((text): ChatTurn => ({ role: 'user', text })),
    message,
    new AbortController().signal,
  );
it('keeps unavailable combinations out of cards', async () => {
  const r = await ask(
    'Vẫn L mà lấy xanh sage được không?',
    'Áo khoác kem cỡ L',
  );
  expect(r?.products).toHaveLength(0);
  expect(r?.answer.reply).toContain('Xanh sage · L');
});
it('reads sizes from tokens and uses real price differences', async () => {
  const r = await ask('Áo khoác kem size L có bằng M không?');
  expect(r?.answer.reply).toContain('25.000đ');
  expect(r?.answer.reply).not.toContain('Kem · M · Kem');
});
it('respects an unchanged size on colour replacement', async () =>
  expect(
    (
      await ask(
        'Đừng đổi size, có trắng thay đen không?',
        'Áo cổ lọ mặc M',
        'Chọn đen nhé',
      )
    )?.products,
  ).toEqual([]));
it('remembers the earlier price when comparing', async () =>
  expect(
    (await ask('Đổi qua hồng tiết kiệm bao nhiêu?', 'Túi rút màu tím'))?.answer
      .reply,
  ).toContain('21.000đ'));
it('matches numeric ranges', async () => {
  expect(
    (await ask('Mũ vành tròn đầu 58cm có caramel không?'))?.products[0]?.price,
  ).toBe(200000);
  expect((await ask('Mũ vành tròn đầu 60cm được ko?'))?.products).toEqual([]);
});
it('normalizes decimal gauges', async () =>
  expect((await ask('Kim móc 3.5mm giá sao?'))?.answer.reply).toContain(
    '19.000đ',
  ));
it('uses the current unit price and remembers quantity for weight', async () => {
  const a = 'Sợi milk cotton hồng phấn';
  const b = 'Ba cuộn này hết bao nhiêu?';
  expect((await ask(b, a))?.answer.reply).toContain('39.000đ');
  expect((await ask('Vậy tổng bao nhiêu gam?', a, b))?.answer.reply).toContain(
    '120 g',
  );
  expect((await ask('Còn đủ 7 cuộn không?', a))?.answer.reply).toContain(
    'chưa đủ',
  );
});
it('checks both ingredients against one budget', async () =>
  expect((await ask('31k đủ mua cả kim với len không?'))?.products).toEqual(
    [],
  ));
it('does not substitute a care FAQ for a purchase', () =>
  expect(
    careIntent('Mua móc khóa tặng bạn mới học móc', careFaq),
  ).toBeUndefined());
it('separates product support from sales', () =>
  expect(
    supportIntent('Túi móc bị dính dầu chà mạnh được không?', careFaq)?.answer,
  ).toContain('tránh chà'));
it('grounds creative intros without accepting prices', () => {
  const args = [
    'Túi vải',
    'Quai dài đeo vai đi học',
    'Tìm túi đi học',
  ] as const;
  expect(
    groundedIntro('Quai dài giúp bạn đeo vai khi đi học.', ...args),
  ).toBeTruthy();
  expect(
    groundedIntro('Quai dài giúp bạn đeo vai khi đi học chỉ 100đ.', ...args),
  ).toBeUndefined();
});
