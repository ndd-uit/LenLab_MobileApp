import { normalized, type ChatTurn } from './chatbot-context.js';
import {
  budgetRequest,
  directProductQuery,
  mentionedKind,
  shoppingText,
} from './shopping-fallback.js';

// Resolve only focused follow-ups. Leave open questions to Gemini and retrieval.
export function continuation(
  history: ChatTurn[],
  message: string,
  memory: ReturnType<typeof preferences>,
) {
  const text = shoppingText(message);
  const kind = memory.kind && directProductQuery(memory.kind);
  if (!kind) return;
  const more =
    /^(?:con |co |cho (?:toi|minh) xem )?(?:mau |cai |mon |loai |san pham )?(?:nao )?khac(?: nua| di)?(?: khong| k| ko| khong a)?$/.test(
      text,
    );
  // A new amount can be embedded in a sentence referring to the previous item.
  const hasAmount = /\b\d+\s*(?:k|ngan|nghin|trieu|d|dong|vnd)\b/.test(text);
  const refersBack =
    /\b(cung loai|loai (?:hang )?(?:vua|do|nay|ay)|mon (?:ay|do|nay|vua)|van (?:muon|can)|giong vay|ngan sach moi|nang ngan sach)\b/.test(
      text,
    );
  const priceOnly =
    (hasAmount &&
      refersBack &&
      !mentionedKind(text) &&
      !/\b(giao hang|phi ship|don hang|voucher|doi sang|chuyen sang|loai khac)\b/.test(
        text,
      )) ||
    /^(?:vay |the )?(?:tang len |nang len |giam xuong |ha xuong |doi thanh |tam |duoi |toi da |khoang )?\d+\s*(?:k|ngan|nghin|trieu|d|dong|vnd)?(?: thi sao| duoc khong| co gi| thoi)?$/.test(
      text,
    );
  const recall =
    /\b(luc nay|vua roi|vua goi y|khi nay)\b/.test(text) &&
    /\b(gia|bao nhieu)\b/.test(text);
  const purpose = memory.purpose && text.includes(memory.purpose);
  const optionRequest =
    (memory.size || memory.color) &&
    /\b(size|mau|con khong|con hang|kich thuoc)\b/.test(text) &&
    !/\b(phoi|hop voi|so sanh|khong lay|khong muon|khong thich|doi tra|giao hang)\b/.test(
      text,
    );
  if (!more && !priceOnly && !recall && !purpose && !optionRequest) return;
  const seen = new Set<string>();
  for (const t of history.slice().reverse()) {
    if (t.role === 'model') {
      const ids = t.text.split('\nID sản phẩm đã gợi ý: ')[1];
      if (ids) for (const id of ids.split(', ')) seen.add(id);
      if (recall && seen.size) break;
    } else if (
      mentionedKind(normalized(t.text)) ||
      (memory.purpose && normalized(t.text).includes(memory.purpose))
    )
      break;
  }
  const cap = memory.maxPrice;
  const strict = memory.strict ?? false;
  return {
    query: kind,
    more,
    recall,
    seen,
    priceOnly,
    purpose,
    optionRequest,
    priced:
      cap === undefined
        ? undefined
        : { query: kind, maxPrice: cap, strict, amount: cap + Number(strict) },
  };
}

// Rebuild only from the caller's bounded history. Do not copy customer text into the index.
export function preferences(history: ChatTurn[], message: string) {
  let state: {
    kind?: string;
    purpose?: string;
    recipient?: string;
    color?: string;
    size?: string;
    maxPrice?: number;
    strict?: boolean;
    excluded: string[];
    gift?: boolean;
  } = { excluded: [] };
  const turns = history.filter((t) => t.role === 'user').map((t) => t.text);
  for (const raw of [...turns, message]) {
    const text = shoppingText(raw);
    const craft =
      !/\b(khong|tru|bo qua)\b/.test(text) && !mentionedKind(text)
        ? text.match(
            /\b(?:thich|hay|dam me|tap|tu) (?:dan moc|dan|moc) (?:len|soi)\b/,
          )?.[0]
        : undefined;
    const purpose =
      craft ??
      text.match(
        /\b(?:treo|gan|moc) (?:len |vao )?(balo|ba lo|tui xach|chia khoa)\b/,
      )?.[0];
    const priced = budgetRequest(raw);
    const kind =
      priced?.query ??
      directProductQuery(raw) ??
      (purpose
        ? craft
          ? 'sợi'
          : 'móc khóa'
        : normalized(mentionedKind(text) ?? '') || undefined);
    const excluded = text.match(
      /\b(?:khong lay|khong muon|khong thich|tru|bo qua) (mu|ao len|khan|tui|moc khoa|thu bong)\b/,
    )?.[1];
    if (excluded) {
      state.excluded.push(excluded);
      if (state.kind && normalized(state.kind).startsWith(excluded)) {
        delete state.kind;
        delete state.purpose;
        delete state.color;
        delete state.size;
      }
      const replacement = mentionedKind(text.replace(excluded, ''));
      if (replacement) state.kind = replacement;
    }
    if (
      !excluded &&
      (/\b(doi sang|chuyen sang|thoi gio|bat dau lai|bo qua yeu cau)\b/.test(
        text,
      ) ||
        (kind && state.kind && normalized(kind) !== normalized(state.kind)))
    )
      state = { excluded: [] };
    if (kind && !excluded) state.kind = kind;
    if (purpose && !excluded) state.purpose = purpose;
    if (/\b(tang (?!len\b)|lam qua|mua qua|qua tang|qua cho)\b/.test(text))
      state.gift = true;
    const recipient = text.match(
      /\b(?:cho|tang|sinh nhat|mung tho|mung tot nghiep) (ban nam|ban nu|ban than|ban gai|ban trai|me|bo|ba|ma|chi|em|anh|nguoi yeu|dong nghiep|co giao|thay giao|ban)\b/,
    )?.[1];
    const color = text.match(
      /\b(?:mau |tong |thich )?(hong|xanh reu|xanh dam|trang|den|nau dat|do)\b/,
    )?.[1];
    const explicitColor = raw
      .toLowerCase()
      .match(
        /(?:^|\s)(đen|trắng|đỏ|be|kem|xám|hồng|xanh rêu|xanh đậm|nâu đất)(?=\s|[?.!,]|$)/,
      )?.[1];
    const size = text.match(/\bsize (s|m|l|xl|xxl)\b/)?.[1];
    if (recipient) state.recipient = recipient;
    if (
      color &&
      (!['do', 'trang', 'den'].includes(color) || text.includes('mau ' + color))
    )
      state.color = color;
    if (explicitColor) state.color = normalized(explicitColor);
    if (size) state.size = size;

    const simple = text.match(
      /\b(duoi )?(\d+)\s*(k|nghin|ngan|chuc|trieu|d|dong|vnd)\b/,
    );
    if (priced || simple) state.strict = priced?.strict ?? Boolean(simple?.[1]);
    if (priced) state.maxPrice = priced.maxPrice;
    else if (simple)
      state.maxPrice =
        Number(simple[2]) *
          (simple[3] === 'trieu'
            ? 1000000
            : simple[3] === 'chuc'
              ? 10000
              : ['d', 'dong', 'vnd'].includes(simple[3])
                ? 1
                : 1000) -
        (simple[1] ? 1 : 0);
    if (text.includes('khong gioi han')) delete state.maxPrice;
  }
  return state;
}
