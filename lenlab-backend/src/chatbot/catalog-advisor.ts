import {
  catalogContext,
  normalized,
  type ChatTurn,
  type ChatProductCard,
} from './chatbot-context.js';
import { money, variantLabel } from './chat.presenter.js';
import type { ChatRepository } from './chat.repository.js';
import { shoppingNeed } from './shopping-needs.js';
import { shoppingText } from './shopping-fallback.js';

type Option = ChatProductCard['variants'][number];
type Choice = { card: ChatProductCard; v: Option };
type Family = { query: string; pattern: RegExp; filter?: RegExp };
const families: Family[] = [
  { query: 'áo khoác', pattern: /\b(cardigan|ao khoac|van thung)\b/ },
  { query: 'cổ lọ', pattern: /\bao (?:len )?co lo\b/ },
  {
    query: 'mũ',
    pattern:
      /\b(?:mu|non)\b.*\b(?:vanh|luon song|vong dau)\b|\bvanh luon song\b/,
    filter: /vanh/,
  },
  { query: 'túi rút', pattern: /\btui rut\b/ },
  { query: 'găng', pattern: /\b(?:gang|bao) tay\b/ },
  { query: 'thỏ', pattern: /\btho (?:bong|khan|quang|nho)\b/ },
  { query: 'gấu', pattern: /\bgau (?:bong|khan|quang|nho)\b/ },
  { query: 'móc khóa', pattern: /\bmoc khoa\b/ },
  { query: 'sợi', pattern: /\bmilk cotton\b/, filter: /milk cotton/ },
  {
    query: 'kim móc',
    pattern: /\bkim (?:moc|can go|\d)|\b\d+ ?(?:ly|mm)\b.*\bkim\b/,
  },
  { query: 'ghim', pattern: /\bghim (?:danh dau|mui)\b/ },
  { query: 'khăn', pattern: /\b(?:merino|cashmere|khan len)\b/ },
  { query: 'hoa cúc', pattern: /\btui .*hoa cuc\b/ },
];
function clean(s: string) {
  return shoppingText(
    s
      .replace(/bé nhất/gi, 'nhỏ nhất')
      .replace(/bé (?=to|nhỏ)/gi, 'mẫu ')
      .replace(/(?:^|\s)(?:bé|đến|trang trí|tìm|đồ)(?=\s|$|[?,.])/giu, ' ')
      .replace(/\bhong\s+(?:z|v|shop|ạ)\b/gi, 'không')
      .replace(/hông/gi, 'không')
      .replace(/(?:^|\s)tui (?=muốn|cần|thích)/gi, ' tôi '),
  );
}
const familyOf = (s: string) => families.find((f) => f.pattern.test(s));
function colors(s: string) {
  return [
    ...new Set(
      s.match(
        /\b(xanh sage|sage|kem|caramel|tim(?: lilac)?|hong(?: phan)?|xanh com|xam(?: dam| nhat)?|den|be|trang|xanh duong|nau dat)\b/g,
      ) ?? [],
    ),
  ];
}
function sizes(raw: string) {
  return [
    ...new Set(
      (normalized(raw).match(/\b(?:xxl|xl|[sml])\b/g) ?? []).map((x) =>
        x.toUpperCase(),
      ),
    ),
  ];
}
function quantity(text: string) {
  const m = text.match(
    /\b(\d{1,3}|hai|ba|bon|nam|sau|bay|tam|chin|muoi) (?:cai|chiec|cuon|moc khoa|doi|con|goi|cay|san pham|tui)\b/,
  );
  if (!m) return;
  return (
    Number(m[1]) ||
    [
      '',
      '',
      'hai',
      'ba',
      'bon',
      'nam',
      'sau',
      'bay',
      'tam',
      'chin',
      'muoi',
    ].indexOf(m[1])
  );
}
function capOf(s: string) {
  const m = s.match(
    /\b(duoi |toi da |con |tam |co |len |chi |ngan sach )?(\d+)\s*(k|nghin|ngan|lit|dong|d)\b/,
  );
  if (m)
    return (
      Number(m[2]) *
        (m[3] === 'lit' ? 100000 : ['dong', 'd'].includes(m[3]) ? 1 : 1000) -
      (m[1] === 'duoi ' ? 1 : 0)
    );
}
function detailContext(history: ChatTurn[], raw: string) {
  const text = clean(raw);
  const current = familyOf(text);
  let family = current;
  let priorSize: string[] = [],
    priorColor: string[] = [],
    priorQuantity: number | undefined,
    priorCap: number | undefined;
  let lastId: string | undefined;
  let head: number | undefined;
  if (!/\b(bat dau lai|doi sang|thoi gio|bo qua yeu cau)\b/.test(text)) {
    for (const turn of history.slice().reverse()) {
      if (turn.role === 'model') {
        const ids = turn.text.split('ID sản phẩm đã gợi ý: ')[1]?.split(', ');
        if (!lastId && ids?.length === 1) lastId = ids[0];
        continue;
      }
      const prev = clean(turn.text);
      const f = familyOf(prev);
      if (family && f && f !== family) break;
      family ??= f;
      if (!priorColor.length) priorColor = colors(prev);
      if (!priorSize.length) priorSize = sizes(turn.text);
      priorQuantity ??= quantity(prev);
      priorCap ??= capOf(prev);
      if (!head && prev.includes('dau'))
        head = Number(prev.match(/(\d+) ?(?:cm|phan)/)?.[1]) || undefined;
      if (/\b(doi sang|bat dau lai|thoi gio|bo qua yeu cau)\b/.test(prev))
        break;
    }
  }
  const follow =
    !current &&
    /\b(cai|loai|ban do|mau|co do|size|lay|van|giu|doi|re hon|nang|con|dau|den|trang|nhat|cuon|bao nhieu|tong|chon|tiet kiem)\b/.test(
      text,
    );
  if (!current && !follow) return;
  const inherit =
    follow || /\b(van|vua|ngan sach|nhu vay|cung loai|luc nay)\b/.test(text);
  return {
    text,
    family,
    lastId,
    follow,
    priorColor,
    priorSize,
    cap: capOf(text) ?? (inherit ? priorCap : undefined),
    count:
      quantity(text) ??
      (follow && /\b(gam|tong|tat ca)\b/.test(text)
        ? priorQuantity
        : undefined),
    color: colors(text).length ? colors(text) : inherit ? priorColor : [],
    size: sizes(raw).length ? sizes(raw) : inherit ? priorSize : [],
    head,
  };
}
function narrow(list: Choice[]) {
  return [...new Set(list.map((x) => x.card))].map((card) => {
    const variants = list.filter((x) => x.card === card).map((x) => x.v);
    const prices = variants.map((v) => v.price);
    return {
      ...card,
      variants,
      price: Math.min(...prices),
      maxPrice: Math.max(...prices),
    };
  });
}
function response(reply: string, list: Choice[] = []) {
  const products = narrow(list).slice(0, 3);
  return { products, answer: { reply, productIds: products.map((p) => p.id) } };
}
function label({ card, v }: Choice) {
  const detail = variantLabel(v);
  return (
    card.name +
    (detail &&
    normalized(detail) !== 'tieu chuan' &&
    !normalized(card.name).includes(normalized(detail))
      ? ' (' + detail + ')'
      : '')
  );
}
function quote(c: Choice) {
  return label(c) + ' — ' + money(c.v.price);
}
function compare(a: Choice, b: Choice) {
  const [low, high] = a.v.price <= b.v.price ? [a, b] : [b, a];
  const diff = high.v.price - low.v.price;
  return response(
    quote(low) +
      '\n' +
      quote(high) +
      '\n' +
      (diff
        ? label(low) + ' rẻ hơn ' + money(diff) + '.'
        : 'Hai lựa chọn có cùng giá.'),
    [low, high],
  );
}

async function lookup(repo: ChatRepository, f: Family, signal: AbortSignal) {
  const rows = await repo.searchProducts(f.query, 0, undefined, signal);
  const ids = catalogContext(rows)
    .filter((p) => !f.filter || f.filter.test(normalized(p.name)))
    .map((p) => p.id);
  return sortedOptions(await repo.cards(ids, signal));
}
function sortedOptions(cards: ChatProductCard[]) {
  return cards
    .flatMap((card) => card.variants.map((v: Option) => ({ card, v })))
    .sort((a, b) => a.v.price - b.v.price);
}
function measured(size: string | null, measure: number) {
  const limits = (size ?? '')
    .match(/\d+(?:[.,]\d+)?/g)
    ?.map((x) => Number(x.replace(',', '.')));
  return limits && measure >= limits[0] && measure <= limits[limits.length - 1];
}

export async function catalogAdvice(
  repo: ChatRepository,
  history: ChatTurn[],
  raw: string,
  signal: AbortSignal,
) {
  const ctx = detailContext(history, raw);
  const t = clean(raw);
  if (
    /\b(?:tang giam mui|tang mui|giam mui|dem hang moc)\b/.test(t) &&
    /\b(mon|dung cu|mua|tim|san pham|goi y|dung gi)\b/.test(t) &&
    !/\b(kim|khong lay|tru|huong dan|cach|bao nhieu|so sanh|loi hon|re hon|goi \d+|chiec)\b/.test(
      t,
    )
  ) {
    const cap = capOf(t);
    const marker = (
      await lookup(
        repo,
        { query: 'ghim', pattern: /./, filter: /\b(danh dau|ghim mui)\b/ },
        signal,
      )
    ).find((c) => cap === undefined || c.v.price <= cap);
    if (marker)
      return response(
        'Bạn có thể dùng ' +
          quote(marker) +
          '. Kẹp ghim vào đầu hàng hoặc vị trí tăng giảm để dễ nhận ra khi móc vòng tiếp theo.',
        [marker],
      );
    return response(
      'Mình chưa tìm thấy ghim đánh dấu mũi còn hàng phù hợp với yêu cầu này.',
    );
  }
  if (
    /\b(tote)\b/.test(t) &&
    /deo vai/.test(t) &&
    /hoa cuc/.test(t) &&
    /cung (mot )?mau|khac nhau|phan biet|khac gi|giong nhau/.test(t)
  ) {
    const rows = catalogContext(
      await repo.searchProducts('hoa cúc', 0, undefined, signal),
    );
    const bags = sortedOptions(
      await repo.cards(
        rows.map((p) => p.id),
        signal,
      ),
    );
    const describe = (c: Choice) => {
      const description = rows
        .find((p) => p.id === c.card.id)
        ?.description.trim();
      return quote(c) + (description ? ' — ' + description : '');
    };
    const tote = bags.find((c) => normalized(c.card.name).includes('tote'));
    const shoulder = bags.find((c) =>
      normalized(c.card.name).includes('deo vai'),
    );
    if (tote && shoulder && tote.card.id !== shoulder.card.id)
      return response(
        ['Đây là hai mẫu khác nhau.', describe(shoulder), describe(tote)].join(
          '\n\n',
        ),
        [shoulder, tote],
      );
  }
  if (
    /danh dau/.test(t) &&
    /\bkim\b/.test(t) &&
    /co san len|du len|khong can len/.test(t)
  ) {
    const pair = await Promise.all(
      ['ghim', 'kim móc'].map(
        async (query) =>
          (await lookup(repo, { query, pattern: /./ }, signal))[0],
      ),
    );
    if (pair.every(Boolean))
      return response(
        'Bạn đã có len nên mình chỉ gợi ý hai dụng cụ. ' +
          pair.map(quote).join(' và ') +
          '. Nhớ chọn cỡ kim theo nhãn sợi nhé.',
        pair,
      );
  }
  // Accessory descriptions can describe a toy, not a separate garment.
  const detail = t.match(
    /\b(quai (?:ngan|dai)|khan (?:xanh duong|xanh la|hong|do|tim|vang|trang))\b/,
  )?.[1];
  if (
    detail &&
    /\b(lien quan|dang mau|mau tui|mau thu bong)\b/.test(t) &&
    !/\b(khong lay|tru|khong thich|ngoai|duoi|tren|size)\b/.test(t) &&
    capOf(t) === undefined
  ) {
    const query = detail.startsWith('quai') ? 'túi' : 'thú bông';
    const rows = catalogContext(
      await repo.searchProducts(query, 0, undefined, signal),
    );
    const matches = rows.filter((p) =>
      normalized(p.description).includes(detail),
    );
    if (matches.length) {
      const cards = await repo.cards(
        matches.map((p) => p.id).slice(0, 3),
        signal,
      );
      const options = cards
        .map((card) => ({ card, v: card.variants[0] }))
        .filter((x) => x.v);
      if (options.length)
        return response(
          (query === 'túi'
            ? 'Mình tìm thấy mẫu có kiểu quai bạn hỏi. '
            : 'Khăn là phụ kiện của thú bông, không bán riêng trong mẫu này. ') +
            options.map(quote).join(', '),
          options,
        );
    }
  }
  const need = shoppingNeed(t);
  if (need) {
    const limit = capOf(t) ?? ctx?.cap;
    const kind = need.query === 'thú bông' ? 'bong' : normalized(need.query);
    const choices = (
      await lookup(
        repo,
        { query: need.query, pattern: /./, filter: need.filter },
        signal,
      )
    ).filter(({ card, v }) => {
      const shade = normalized(v.color || card.name + ' ' + v.name);
      return (
        (' ' + normalized(card.name) + ' ').includes(' ' + kind + ' ') &&
        (!need.color || need.color.test(shade)) &&
        (!need.avoid ||
          !need.avoid.test(normalized(card.name + ' ' + shade))) &&
        (limit === undefined || v.price <= limit)
      );
    });
    if (need.largest)
      choices.sort(
        (a, b) => parseFloat(b.v.size || '0') - parseFloat(a.v.size || '0'),
      );
    const pick = choices[0];
    if (pick)
      return response('Mình gợi ý ' + quote(pick) + '. ' + need.reason, [pick]);
    return response(
      'Mình chưa tìm thấy mẫu ' +
        need.query +
        ' còn hàng đáp ứng đủ yêu cầu. Bạn muốn xem loại khác hay đổi tiêu chí nào không?',
    );
  }
  if (
    /them cho tron don|mua kem|mua them cho du/.test(t) &&
    capOf(t) !== undefined
  ) {
    const limit = capOf(t)!;
    const rows = catalogContext(
      await repo.searchProducts('', 0, limit, signal),
    );
    if (!rows.some((p) => p.minPriceVnd <= limit))
      return response(
        'Mình chưa thấy món nào còn hàng trong mức giá này để thêm vào đơn.',
      );
  }
  if (
    /\b(doi tra|khong lay|khong muon|tru|ngoai|mau khac|cai khac|loai khac|huong dan|giat|lam sach|bo qua mau|phi ship|giao hang)\b/.test(
      t,
    )
  )
    return;
  if (
    /\bkim\b/.test(t) &&
    /\b(?:len|soi)\b/.test(t) &&
    /\b(?:va|voi|ca)\b/.test(t) &&
    capOf(t) !== undefined &&
    !/kim moc len/.test(t)
  ) {
    const [hooks, yarns] = await Promise.all(
      ['kim móc', 'sợi'].map((query) =>
        lookup(repo, { query, pattern: /./ }, signal),
      ),
    );
    if (hooks.length && yarns.length) {
      const a = hooks[0],
        b = yarns[0],
        total = a.v.price + b.v.price;
      const enough = total <= capOf(t)!;
      return response(
        (enough ? 'Đủ nhé. ' : 'Ngân sách này chưa đủ. ') +
          quote(a) +
          ' và ' +
          quote(b) +
          '. Tổng tiền hàng là ' +
          money(total) +
          ', chưa tính vận chuyển.',
        enough ? [a, b] : [],
      );
    }
  }
  if (
    !ctx?.family ||
    /\b(lam|dan|moc) .*\b(het may cuon|bao nhieu cuon)\b/.test(t)
  )
    return;
  if (
    !familyOf(t) &&
    capOf(t) !== undefined &&
    !ctx.color.length &&
    !ctx.size.length
  )
    return;
  if (/\b(chuyen sang|doi sang)\b/.test(t) && capOf(t) !== undefined) return;
  const { family: f, follow, cap, count, priorColor, priorSize } = ctx;
  const comparePrice =
    /\b(mem gia hon|chenh|tiet kiem|re hon|loi hon|mac hon|bang|so sanh|doi qua|doi mau)\b/.test(
      t,
    );
  const dimension = raw
    .toLowerCase()
    .match(/(\d+(?:[.,]\d+)?)\s*(mm|ly|cm|phân)\b/);
  const measure = dimension
    ? Number(dimension[1].replace(',', '.'))
    : follow && f.query === 'mũ'
      ? ctx.head
      : undefined;
  const intent =
    /\b(con hang|con du|con khong|con ko|con chu|du khong|bao nhieu|bn|nhiu|gioi han|con l|may ly|re nhat|co nao|co gi|size|dang ban|nho nhat|to nhat|lon nhat|gia|mac hon|du k|dong gia|cao nhieu|lay co|con size)\b/.test(
      t,
    );
  if (
    /\b(khong lay loai|dung lay|khong thich|khong phai|khong can|khong mua)\b/.test(
      t,
    )
  )
    return;
  const option = ctx.size.length || ctx.color.length;
  if (!(
    (f.query === 'khăn' && cap !== undefined) ||
    comparePrice ||
    dimension ||
    intent ||
    count ||
    follow ||
    (/\b(merino|cashmere)\b/.test(t) &&
      /\b(ngan sach|\d+k|bao nhieu)\b/.test(t)) ||
    (option && /\b(con|tim lilac|mua|co khong|chi lay|thich|tang)\b/.test(t))
  ))
    return;

  if (
    /\b(san pham khac|doi sang|chuyen sang)\b/.test(t) &&
    !option &&
    !dimension
  )
    return;
  if (
    /\b(merino|cashmere)\b/.test(t) === false &&
    f.query === 'khăn' &&
    !follow
  )
    return;
  if (f.query === 'móc khóa' && !count) return;
  if (f.query === 'hoa cúc' && !follow) return;
  if (f.query === 'mũ' && !dimension && !follow) return;
  if (f.query === 'găng' && !option && !follow) return;
  if (
    /\b(gau|tho)\b/.test(t) &&
    /\b(tang|trang tri|ban hoc|de ban)\b/.test(t) &&
    !measure
  )
    return;
  let all = await lookup(repo, f, signal);
  if (!all.length) return;
  if (f.query === 'thỏ' && /\bgau\b/.test(t) && comparePrice) {
    const bears = await lookup(repo, { query: 'gấu', pattern: /gau/ }, signal);
    if (bears.length) return compare(all[0], bears[0]);
  }
  if (f.query === 'khăn') {
    if (t.includes('merino') && t.includes('cashmere')) {
      const a = all.find((x) => normalized(x.card.name).includes('merino')),
        b = all.find((x) => normalized(x.card.name).includes('cashmere'));
      if (a && b) {
        const result = compare(a, b);
        if (cap !== undefined) {
          result.products = result.products.filter((p) => p.price <= cap);
          result.answer.productIds = result.products.map((p) => p.id);
          result.answer.reply += ' Mình chỉ gửi thẻ các mẫu trong ngân sách.';
        }
        return result;
      }
    }
    const material = t.match(/\b(merino|cashmere)\b/)?.[0];
    if (!material) return;
    all = all.filter((x) => normalized(x.card.name).includes(material));
  }
  if (f.query === 'móc khóa') {
    if (follow && ctx.lastId) all = all.filter((x) => x.card.id === ctx.lastId);
    else {
      const motif = t.match(/\b(heo|dau tay|hoa|ca rot)\b/)?.[0];
      if (!motif) return;
      all = all.filter((x) => normalized(x.card.name).includes(motif));
    }
  }
  if (!all.length) return;
  if (f.query === 'ghim') {
    const packs = [
      ...t.matchAll(/\b(?:(\d+) goi )?(\d+) (?:cai|chiec)\b/g),
    ].map((m) => ({
      n: Number(m[1] ?? 1),
      item: all.find((x) => parseInt(x.v.size ?? '') === Number(m[2])),
    }));
    if (
      packs.length === 2 &&
      packs.every((p) => p.item && p.n > 0 && p.n <= p.item.v.stock)
    ) {
      const [a, b] = packs.sort(
        (x, y) => x.item!.v.price * x.n - y.item!.v.price * y.n,
      );
      const sum = (p: typeof a) => p.item!.v.price * p.n;
      return response(
        packs
          .map((p) => p.n + ' gói ' + p.item!.v.size + ' giá ' + money(sum(p)))
          .join('. ') +
          '. ' +
          (sum(a) === sum(b)
            ? 'Hai cách bằng giá.'
            : 'Phương án đầu tiết kiệm ' + money(sum(b) - sum(a)) + '.'),
        [a.item!, b.item!],
      );
    }
    return;
  }
  let sizesWanted = ctx.size;
  let colorsWanted = ctx.color;
  if (t.includes(' thay ') && !comparePrice)
    colorsWanted = colors(t.split(' thay ')[0]);
  if (comparePrice && follow) {
    if (
      colorsWanted.length === 1 &&
      priorColor.length === 1 &&
      colorsWanted[0] !== priorColor[0]
    )
      colorsWanted = [...colorsWanted, ...priorColor];
    if (
      sizesWanted.length === 1 &&
      priorSize.length === 1 &&
      sizesWanted[0] !== priorSize[0]
    )
      sizesWanted = [...sizesWanted, ...priorSize];
  }
  const byColor = (x: Choice, c: string) =>
    (' ' + normalized(x.v.color || x.card.name) + ' ').includes(' ' + c + ' ');
  const allowed = all.filter(
    (x) =>
      (!colorsWanted.length || colorsWanted.some((c) => byColor(x, c))) &&
      (!sizesWanted.length ||
        sizesWanted.includes((x.v.size ?? '').toUpperCase())),
  );
  const displayColors: Record<string, string> = {
    den: 'đen',
    trang: 'trắng',
    tim: 'tím',
    hong: 'hồng',
    xam: 'xám',
  };
  const criteria = [
    ...colorsWanted.map(
      (c) =>
        all.map((x) => x.v.color).find((s) => s && normalized(s).includes(c)) ??
        displayColors[c] ??
        c,
    ),
    ...sizesWanted,
    dimension?.[0],
  ]
    .filter(Boolean)
    .join(' · ');
  let list = allowed;
  if (measure !== undefined && !/\b(hop|vali|ke sach)\b/.test(t)) {
    const isMm = /mm|ly/.test(dimension?.[2] ?? '');
    list = list.filter(
      (x) =>
        new RegExp(isMm ? 'mm' : 'cm', 'i').test(x.v.size ?? '') &&
        (/\b(?:hon|tren) \d+ ?cm\b/.test(t)
          ? parseFloat(x.v.size ?? '') > measure
          : measured(x.v.size, measure)),
    );
  }
  if (!list.length) {
    const options = [...new Set(all.map((x) => variantLabel(x.v)))]
      .filter((s) => s && normalized(s) !== 'tieu chuan')
      .slice(0, 8);
    return response(
      'Mình chưa thấy ' +
        all[0].card.name +
        ' còn bán đúng lựa chọn ' +
        criteria +
        '. ' +
        (options.length ? 'Hiện có ' + options.join(', ') + '. ' : '') +
        'Bạn có muốn đổi lựa chọn không?',
    );
  }
  if (
    comparePrice &&
    list.length >= 2 &&
    (sizesWanted.length > 1 ||
      colorsWanted.length > 1 ||
      (f.query === 'hoa cúc' && !/chot|lay cai/.test(t)))
  ) {
    const a = list[0];
    const b = list.find((x) =>
      sizesWanted.length > 1
        ? x.v.size !== a.v.size
        : colorsWanted.length > 1
          ? x.v.color !== a.v.color
          : x.card.id !== a.card.id,
    );
    if (b) return compare(a, b);
  }
  if (cap !== undefined) {
    const within = list.filter((x) => x.v.price <= cap);
    if (!within.length)
      return response(
        quote(list[0]) +
          ' là mức thấp nhất mình tìm thấy cho lựa chọn này, vượt ngân sách của bạn. Bạn có muốn tăng ngân sách không?',
      );
    list = within;
  }
  if (
    /\b(to nhat|lon nhat|nho nhat|be nhat)\b/.test(t) &&
    list.every((x) => /^\d+ cm$/.test(x.v.size ?? ''))
  ) {
    list.sort((a, b) => parseInt(a.v.size!) - parseInt(b.v.size!));
    list = [/\b(be|nho) nhat\b/.test(t) ? list[0] : list[list.length - 1]];
  }

  if (f.query === 'hoa cúc' && follow && t.includes('re hon'))
    list = list.slice(0, 1);
  if (count && count > 0) {
    if (list.length !== 1)
      return response(
        'Bạn muốn chọn phân loại nào để mình tính chính xác? ' +
          list.map(quote).join(', '),
        list,
      );
    const a = list[0];
    if (count > a.v.stock)
      return response(
        label(a) +
          ' hiện chỉ còn ' +
          a.v.stock +
          ', chưa đủ ' +
          count +
          ' như bạn cần.',
      );
    const grams = a.card.name.match(/\b(\d+)\s*g\b/i);
    if (grams && /\b(gam|gram|khoi luong)\b/.test(t))
      return response(
        count +
          ' cuộn × ' +
          grams[1] +
          ' g = ' +
          count * Number(grams[1]) +
          ' g.',
        [a],
      );
    const total = count * a.v.price;
    const over = cap !== undefined && total > cap;
    return response(
      label(a) +
        ': ' +
        count +
        ' × ' +
        money(a.v.price) +
        ' = ' +
        money(total) +
        ' chưa tính phí vận chuyển.' +
        (over ? ' Tổng này vượt ngân sách của bạn.' : ''),
      over ? [] : [a],
    );
  }
  if (list.length > 1 && f.query === 'găng' && !colorsWanted.length) return;
  if (f.query === 'hoa cúc' && !t.includes('re hon')) return;
  return response(
    (measure && f.query === 'mũ'
      ? 'Theo số đo của bạn, mình gợi ý '
      : 'Hiện còn ') +
      list.slice(0, 6).map(quote).join('\n') +
      '.' +
      (cap !== undefined ? ' Trong ngân sách của bạn.' : ''),
    list.slice(0, 6),
  );
}
