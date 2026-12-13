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

// Match complete, unconstrained requests only. Keep color, budget, exclusions
// and contextual follow-ups on the normal planning path.
export function directProductQuery(message: string) {
  const kind = normalized(message)
    .replace(
      /^(?:(?:toi|minh|em|anh|chi|t) )?(?:dang )?(?:muon |can )?(?:mua|tim mua|xem) /,
      '',
    )
    .replace(/^(?:mot |1 )?(?:chiec|cai) /, '')
    .replace(/ (?:nhe|a|voi)$/, '');
  return productKinds.find((name) => normalized(name) === kind);
}

function shoppingText(message: string) {
  return normalized(message.replace(/(\d)[.,](?=\d{3}(?!\d))/g, '$1')).replace(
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
  const text = shoppingText(message);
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

// Only carry the last shopping request across consecutive "another one" turns.
export function alternativeRequest(message: string, history: ChatTurn[]) {
  const another = (text: string) =>
    /^(?:con |cho (?:toi|minh) xem )?(?:mau |cai |mon |loai |san pham )?(?:nao )?khac(?: nua| di)?(?: khong| k| ko| khong a)?$/.test(
      normalized(text),
    );
  if (!another(message)) return;
  const seen = new Set<string>();
  for (let i = history.length - 1; i >= 0; i--) {
    const turn = history[i];
    if (turn.role === 'model') {
      const ids = turn.text.split('\nID sản phẩm đã gợi ý: ')[1];
      if (ids) for (const id of ids.split(', ')) seen.add(id);
      continue;
    }
    if (another(turn.text)) continue;
    if (!seen.size) return;
    const priced = budgetRequest(turn.text, history.slice(0, i));
    const query =
      priced?.query ?? directProductQuery(turn.text.replace(/^tìm /i, ''));
    if (query) return { query, priced, seen };
    return;
  }
}

export function shoppingFallback(
  message: string,
  history: ChatTurn[],
  changing: boolean,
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
  const kind = types.at(-1);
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
        if (kind && !(' ' + name + ' ').includes(' ' + kind + ' ')) return [];
        if (avoid && (' ' + name + ' ').includes(' ' + avoid + ' ')) return [];
        const matches = row.options.filter(
          (v: { color?: string; size?: string; priceVnd: number }) =>
            (cap === undefined || v.priceVnd <= cap) &&
            (!size || normalized(v.size ?? '') === size) &&
            (!color ||
              (' ' + normalized(v.color || name) + ' ').includes(
                ' ' + color + ' ',
              )),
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
      .slice(0, /\b(mot mon|1 mon|mot mau)\b/.test(text) ? 1 : 2)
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
