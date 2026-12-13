import { normalized, type ChatTurn } from './chatbot-context.js';
import { budgetRequest, directProductQuery } from './shopping-fallback.js';

// Rebuild only from the caller's bounded history. Do not copy customer text into the index.
export function preferences(history: ChatTurn[], message: string) {
  let state: {
    kind?: string;
    recipient?: string;
    color?: string;
    size?: string;
    maxPrice?: number;
    excluded: string[];
    gift?: boolean;
  } = { excluded: [] };
  const turns = history.filter((t) => t.role === 'user').map((t) => t.text);
  for (const raw of [...turns, message]) {
    const text = normalized(raw);
    const priced = budgetRequest(raw);
    const kind =
      priced?.query ??
      directProductQuery(raw) ??
      text.match(
        /\b(ao len|mu len|tui|khan|moc khoa|thu bong|gang tay|tat len)\b/,
      )?.[1];
    const excluded = text.match(
      /\b(?:khong lay|khong muon|khong thich|tru|bo qua) (mu|ao len|khan|tui|moc khoa|thu bong)\b/,
    )?.[1];
    if (excluded) {
      state.excluded.push(excluded);
      if (state.kind && normalized(state.kind).startsWith(excluded))
        delete state.kind;
    }
    if (
      !excluded &&
      (/\b(doi sang|thoi gio|bat dau lai|bo qua yeu cau)\b/.test(text) ||
        (kind && state.kind && normalized(kind) !== normalized(state.kind)))
    )
      state = { excluded: [] };
    if (kind && !excluded) state.kind = kind;
    if (/\b(tang|lam qua|mua qua)\b/.test(text)) state.gift = true;
    const recipient = text.match(
      /\b(?:cho|tang) (ban gai|ban trai|me|bo|chi|em|nguoi yeu|dong nghiep)\b/,
    )?.[1];
    const color = text.match(
      /\b(?:mau |tong |thich )?(hong|xanh reu|xanh dam|trang|den|nau dat|do)\b/,
    )?.[1];
    const size = text.match(/\bsize (s|m|l|xl|xxl)\b/)?.[1];
    if (recipient) state.recipient = recipient;
    if (
      color &&
      (!['do', 'trang', 'den'].includes(color) || text.includes('mau ' + color))
    )
      state.color = color;
    if (size) state.size = size;

    const simple = text.match(/\b(duoi )?(\d+)\s*(k|nghin|ngan|chuc|trieu)\b/);
    if (priced) state.maxPrice = priced.maxPrice;
    else if (simple)
      state.maxPrice =
        Number(simple[2]) *
          (simple[3] === 'trieu'
            ? 1000000
            : simple[3] === 'chuc'
              ? 10000
              : 1000) -
        (simple[1] ? 1 : 0);
    if (text.includes('khong gioi han')) delete state.maxPrice;
  }
  return state;
}
