import { expect, it } from 'vitest';
import { preferences } from './chat-memory.js';
const history = [
  'Mua quà tặng bạn gái',
  'dưới 150k',
  'không lấy mũ',
  'màu hồng',
].map((text) => ({ role: 'user' as const, text }));
it('combines preferences across short turns without carrying model prices', () => {
  expect(
    preferences(
      [...history, { role: 'model', text: 'mẫu 300k' }],
      'còn cái khác k',
    ),
  ).toMatchObject({
    recipient: 'ban gai',
    gift: true,
    maxPrice: 149999,
    excluded: ['mu'],
    color: 'hong',
  });
});
it('resets prior preferences when switching topics', () => {
  expect(preferences(history, 'đổi sang áo len size L')).toEqual({
    kind: 'ao len',
    size: 'l',
    excluded: [],
  });
});
