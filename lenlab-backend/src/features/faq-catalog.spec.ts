import { describe, it, expect } from 'vitest';
import { AdminCatalogService } from '../admin/catalog.service.js';
import { ChatRepository } from '../chatbot/chat.repository.js';
import { careFaq } from '../chatbot/guidance.js';
import { ContentService } from './content.service.js';

const first = {
  id: 'old',
  question: 'Giao hàng thế nào?',
  answer: 'Giao tận nhà.',
  category: 'shipping',
  keywords: ['giao'],
  is_active: true,
};
function setup(seed = [first]) {
  const rows = structuredClone(seed);
  const db = {
    client: {
      from: (table: string) => {
        expect(table).toBe('faq_items');
        let patch: any,
          key: string | undefined,
          insert = false,
          start = 0,
          end = 0;
        const q = {
          select: () => q,
          order: () => q,
          range: (a: number, b: number) => {
            start = a;
            end = b;
            return q;
          },
          abortSignal: async () => ({ data: rows.slice(start, end + 1) }),
          insert: (value: any) => {
            insert = true;
            patch = value;
            return q;
          },
          update: (value: any) => {
            patch = value;
            return q;
          },
          eq: (_: string, id: string) => {
            key = id;
            return q;
          },
          maybeSingle: async () => {
            if (insert) {
              if (rows.some((r) => r.id === patch.id))
                throw Error('duplicate insert');
              rows.push({ id: 'new', ...patch });
              return { data: rows.at(-1) };
            }
            const row = rows.find((r) => r.id === key);
            if (row) Object.assign(row, patch);
            return { data: row };
          },
        };
        return q;
      },
    },
  } as never;
  return {
    rows,
    admin: new AdminCatalogService(db, {} as never),
    customer: new ContentService(db),
    bot: new ChatRepository(db),
  };
}

describe('shared FAQ catalog', () => {
  it('keeps reads side-effect free and hides default answers across customer and chat even after renaming', async () => {
    const { admin, customer, bot, rows } = setup();
    const base = careFaq[0];
    expect((await admin.list('faq')).total).toBe(1 + careFaq.length);
    expect(await customer.faq()).toHaveLength(1 + careFaq.length);
    expect(rows).toEqual([first]);
    await admin.save('faq', base.id, { is_active: false });
    expect(rows).toHaveLength(2);
    for (const items of [await customer.faq(), await bot.faq()]) {
      expect(items.some((x) => x.question === base.question)).toBe(false);
    }
    await admin.save('faq', base.id, {
      question: 'Phơi áo ở đâu?',
      answer: 'Phơi ngang.',
      is_active: true,
    });
    for (const items of [await customer.faq(), await bot.faq()]) {
      expect(items.filter((x) => x.id === base.id)).toMatchObject([
        { question: 'Phơi áo ở đâu?', answer: 'Phơi ngang.' },
      ]);
      expect(items.some((x) => x.question === base.question)).toBe(false);
    }
    expect(rows).toHaveLength(2);
    expect(rows[0]).toEqual(first);
    expect(careFaq[0].question).not.toBe('Phơi áo ở đâu?');
  });
  it('creates hidden, publishes, hides without deleting, and keeps internal keywords private', async () => {
    const { admin, customer, bot, rows } = setup();
    await admin.save('faq', undefined, {
      question: 'Đóng gói?',
      answer: 'Có.',
      category: 'orders',
      keywords: [' quà ', 'quà', ''],
    });
    expect(await customer.faq('Đóng gói?')).toEqual([]);
    await admin.save('faq', 'new', { is_active: true });
    expect(await bot.faq()).toContainEqual(
      expect.objectContaining({ id: 'new', keywords: ['quà'] }),
    );
    expect((await customer.faq('Đóng gói?'))[0]).not.toHaveProperty('keywords');
    await admin.save('faq', 'new', { is_active: false });
    expect((await bot.faq()).some((row) => row.id === 'new')).toBe(false);
    expect(rows[1].answer).toBe('Có.');
    await expect(admin.remove('faq', 'old')).rejects.toThrow();
    expect(rows[0]).toEqual(first);
  });
  it('rejects invalid edits and duplicate questions, including hidden and built-in titles', async () => {
    const { admin, rows } = setup();
    for (const patch of [
      { question: '  GIAO  HÀNG THẾ NÀO? ' },
      { question: careFaq[0].question },
      { question: ' ' },
      { category: 'unknown' },
      { keywords: Array(31).fill('a') },
      { is_active: null },
    ]) {
      await expect(
        admin.save('faq', undefined, {
          question: 'Test',
          answer: 'Test',
          ...patch,
        }),
      ).rejects.toThrow();
    }
    await expect(
      admin.save('faq', 'missing', { is_active: true }),
    ).rejects.toThrow();
    expect(rows).toEqual([first]);
  });
  it('respects hidden legacy matches and does not truncate beyond the first database page', async () => {
    const records = Array.from({ length: 501 }, (_, i) => ({
      ...first,
      id: String(i),
      question: 'Q' + i,
    }));
    records[0] = { ...first, question: careFaq[0].question, is_active: false };
    const { admin, customer, bot } = setup(records);
    expect((await admin.list('faq', 11)).data[0].id).toBe('500');
    for (const items of [await customer.faq(), await bot.faq()]) {
      expect(items.some((x) => x.question === careFaq[0].question)).toBe(false);
      expect(items.some((x) => x.id === '500')).toBe(true);
    }
  });
});
