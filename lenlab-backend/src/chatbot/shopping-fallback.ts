import { guidance } from './guidance.js';
export function matchesColor(
  name: string,
  color: string | null | undefined,
  wanted: string,
) {
  const values = color
    ? [color]
    : [name, ...(guidance.get(name)?.colors ?? [])];
  return values.some((value) =>
    (' ' + normalized(value) + ' ').includes(' ' + wanted + ' '),
  );
}
import {
  normalized,
  type ChatAnswer,
  type ChatTurn,
  type catalogContext,
} from './chatbot-context.js';

type Candidate = ReturnType<typeof catalogContext>[number];

const productKinds = [
  'áo len',
  'áo khoác len',
  'mũ',
  'mũ len',
  'túi',
  'khăn',
  'găng tay',
  'tất len',
  'móc khóa',
  'thú bông',
  'sợi',
  'beanie',
  'kim móc',
];

export function matchesKind(name: string, kind: string) {
  const title = normalized(name);
  const type = normalized(kind);
  if (normalized(guidance.get(name)?.kind ?? '') === type) return true;
  // A scarf worn by a toy is not a scarf for sale.
  if (/^(?:thu|tho|gau|cuu|meo|cho|heo) bong\b/.test(title))
    return type === 'thu bong';
  return (' ' + title + ' ').includes(' ' + type + ' ');
}

// Match complete, unconstrained requests only. Keep color, budget, exclusions
// and contextual follow-ups on the normal planning path.
export function directProductQuery(message: string) {
  const kind = normalized(message)
    .replace(/^(?:thoi )?(?:doi|chuyen) sang /, '')
    .replace(
      /^(?:(?:toi|minh|em|anh|chi|t) )?(?:dang )?(?:muon |can )?(?:mua|tim mua|xem) /,
      '',
    )
    .replace(/^(?:mot |1 )?(?:chiec|cai) /, '')
    .replace(/ (?:nhe|a|voi)$/, '')
    .replace(/^khan len$/, 'khan');
  return productKinds.find((name) => normalized(name) === kind);
}

export function mentionedKind(text: string) {
  if (/\b(?:dan|moc) khan (?:soc|bang soi)\b/.test(text)) return 'sợi';
  if (/\bpha soi\b/.test(text) && !/\bcuon\b/.test(text)) return;
  if (/\bnon len\b/.test(text)) return 'mũ';
  if (/\b(tho|gau|cuu) (?:bong|quang|khan|tai)\b/.test(text)) return 'thú bông';
  if (/\b(ao khoac|cardigan|ao (?:co chu v|cuc|hai tui))\b/.test(text))
    return 'áo khoác len';
  if (
    /\b(ao (?:co lo|co cao|co gap|giu am|xanh|dai tay)|ao len)\b/.test(text) &&
    !/\b(ao len va|voi ao len)\b/.test(text)
  )
    return 'áo len';
  const matches = productKinds.filter((k) =>
    (' ' + text + ' ').includes(' ' + normalized(k) + ' '),
  );
  const unique = matches.filter(
    (k) =>
      !matches.some(
        (other) => other !== k && normalized(other).includes(normalized(k)),
      ),
  );
  return unique.length === 1 ? unique[0] : undefined;
}

export function shoppingText(message: string) {
  return normalized(message.replace(/(\d)[.,](?=\d{3}(?!\d))/g, '$1'))
    .replace(
      /\b(?:(mot|hai|ba|bon|nam|\d+) )?tram ruoi\b/g,
      (_, n) =>
        String(
          (Number(n) ||
            (
              { mot: 1, hai: 2, ba: 3, bon: 4, nam: 5 } as Record<
                string,
                number
              >
            )[n] ||
            1) *
            100 +
            50,
        ) + 'k',
    )
    .replace(
      /\b(\d+|mot|hai|ba) (xi|lit)(?: (ruoi))?\b/g,
      (_, n, _unit, half) =>
        String(
          (Number(n) ||
            ({ mot: 1, hai: 2, ba: 3 } as Record<string, number>)[n]) *
            100 +
            (half ? 50 : 0),
        ) + 'k',
    )
    .replace(
      /\b(tam|khoang|duoi|toi da) (\d{2,3})(?= (?:do lai|thoi|la cung)\b)/g,
      '$1 $2k',
    )
    .replace(
      /\b(\d+)\s*chuc(?:\s+(?:ngan|nghin|k))?\b/g,
      (_, n) => String(Number(n) * 10) + 'k',
    );
}

export function budgetRequest(
  message: string,
  history: ChatTurn[] = [],
):
  | { query: string; amount: number; strict: boolean; maxPrice: number }
  | undefined {
  const text = shoppingText(message)
    .replace(/^(?:thoi )?(?:minh |toi |em )?(?:chuyen|doi) sang /, '')
    .replace(
      / (?:nhe )?(?:shop )?(?:co gi|co mau nao|duoc khong|thi sao)(?: khong)?$/,
      '',
    )
    .replace(
      /^(?:vay |the )?(?:tang len |nang len |giam xuong |ha xuong |doi thanh )?(?=\d)/,
      '',
    )
    .replace(/ (?:thi sao|duoc khong|co gi)$/, '');
  const match = text.match(
    /^(.*?)(?:voi )?(?:muc )?(?:tam gia |tam |gia |khoang |ngan sach |toi da |duoi )?(\d+)\s*(k|ngan|nghin|trieu|d|dong|vnd)?(?: khong| k| thoi| nhe| a)?$/,
  );
  if (!match || (!match[3] && match[2].length < 4)) return;
  const amount =
    Number(match[2]) *
    (match[3] === 'trieu'
      ? 1000000
      : ['k', 'ngan', 'nghin'].includes(match[3])
        ? 1000
        : 1);
  if (amount <= 0 || amount > 1_000_000_000) return;
  const prefix = match[1].trim().replace(/^co /, '');
  let query = directProductQuery(prefix);
  if (!prefix) {
    const previous = history
      .slice()
      .reverse()
      .find((t) => t.role === 'user');
    if (previous)
      query =
        directProductQuery(previous.text) ??
        budgetRequest(previous.text)?.query;
  }
  if (!query) return;
  const strict = /\bduoi\b/.test(text);
  return { query, amount, strict, maxPrice: strict ? amount - 1 : amount };
}

export function shoppingFallback(
  message: string,
  history: ChatTurn[],
  changing: boolean,
  limit = 2,
) {
  const current = shoppingText(message);
  if (
    /\b(don hang|giao hang|voucher|tra hang|thanh toan|phi ship|dat hang|chuyen khoan|chinh sach|khuyen mai)\b/.test(
      current,
    )
  )
    return;
  const previous = history
    .filter((t) => t.role === 'user')
    .slice(-2)
    .map((t) => shoppingText(t.text));
  const follow =
    changing ||
    /^(duoi|chi lay|tam|mau|cho ban|cho me|cho bo|khong lay|dung lay)\b/.test(
      current,
    );
  const text = follow ? [...previous, current].join(' ') : current;
  const gift = /\b(qua tang|lam qua|mua qua|tang|sinh nhat)\b/.test(text);
  const style = /\b(phoi|mac|hop voi)\b/.test(text);
  const avoid = text.match(
    /\b(?:khong lay|dung lay|khong muon|khong thich|tru) (mu|tui|khan|ao|moc khoa|thu bong)\b/,
  )?.[1];
  const types =
    text
      .match(
        /\b(mu|tui|khan|gang tay|tat len|ao khoac len|ao len|moc khoa|thu bong|soi|beanie|kim moc)\b/g,
      )
      ?.filter((x) => x !== avoid) ?? [];
  const kind =
    !avoid && !follow ? (mentionedKind(text) ?? types.at(-1)) : types.at(-1);
  if (!gift && !kind && !/\b(goi y|tu van|phu kien|san pham)\b/.test(text))
    return;
  const price = [
    ...text.matchAll(
      /\b(\d+)\s*(k|ngan|nghin|trieu|d|dong|vnd)\b|\b(\d{4,})\b/g,
    ),
  ].at(-1);
  const cap = price
    ? Number(price[1] ?? price[3]) *
        (price[2] === 'trieu'
          ? 1000000
          : ['k', 'ngan', 'nghin'].includes(price[2])
            ? 1000
            : 1) -
      (text.slice(0, price.index).endsWith('duoi ') ? 1 : 0)
    : undefined;
  const color = style
    ? undefined
    : text.match(/\b(hong|xanh reu|nau dat|den|trang|be)\b/g)?.at(-1);
  const size = text.match(/\bsize (s|m|l|xl|xxl)\b/)?.[1];
  const knownRecipient =
    /\b(tang|cho) (ban|me|bo|nguoi|chi|anh|em|dong nghiep)\b/.test(text);
  return (rows: Candidate[]): ChatAnswer => {
    const ranked = rows
      .flatMap((row) => {
        const name = normalized(row.name);
        if (kind && !matchesKind(name, kind)) return [];
        if (avoid && (' ' + name + ' ').includes(' ' + avoid + ' ')) return [];
        const matches = row.options.filter(
          (v: { color?: string; size?: string; priceVnd: number }) =>
            (cap === undefined || v.priceVnd <= cap) &&
            (!size || normalized(v.size ?? '') === size) &&
            (!color || matchesColor(row.name, v.color, color)),
        );
        if (!matches.length) return [];
        const priority =
          gift && !kind
            ? ['moc khoa', 'khan', 'thu bong', 'tui', 'mu'].findIndex((k) =>
                name.includes(k),
              )
            : 0;
        return [
          {
            id: row.id,
            priority: priority < 0 ? 8 : priority,
            price: matches[0].priceVnd,
          },
        ];
      })
      .sort((a, b) => a.priority - b.priority || a.price - b.price);
    if (gift && !kind && ranked.length > 1) {
      const other = ranked.findIndex((r) => r.priority !== ranked[0].priority);
      if (other > 1) ranked.splice(1, 0, ...ranked.splice(other, 1));
    }
    const ids = ranked
      .slice(0, /\b(mot mon|1 mon|mot mau)\b/.test(text) ? 1 : limit)
      .map((r) => r.id);
    return {
      productIds: ids,
      reply: 'Gợi ý từ danh mục',
      mode: gift ? 'gift' : style ? 'style' : size ? 'detail' : 'recommend',
      ask: !ids.length
        ? color
          ? 'color'
          : 'category'
        : gift && !knownRecipient
          ? 'recipient'
          : cap === undefined
            ? 'budget'
            : 'none',
    };
  };
}
