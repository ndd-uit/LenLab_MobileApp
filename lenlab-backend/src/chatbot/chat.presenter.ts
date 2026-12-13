import { guidance } from './guidance.js';
import { matchesKind } from './shopping-fallback.js';
import type { ChatAnswer } from './chatbot-context.js';
import { normalized, type ChatProductCard } from './chatbot-context.js';

const followUp = {
  recipient: 'Bạn định tặng ai để mình chọn món hợp hơn?',
  budget: 'Bạn muốn chi tối đa bao nhiêu cho lần mua này?',
  style: 'Bạn thích kiểu tối giản hay muốn có điểm nhấn nổi bật?',
  color: 'Bạn có muốn thử thêm tông màu khác không?',
  occasion: 'Bạn định dùng món này vào dịp nào?',
  category: 'Bạn muốn xem đồ mặc, phụ kiện hay đồ trang trí?',
  none: '',
};

// Choose styling advice by verified product name, never by untrusted model prose.
function reason(product: ChatProductCard, gift: boolean) {
  const advice = guidance.get(product.name);
  if (advice) return advice.reason;
  const name = normalized(product.name);
  if (name.includes('moc khoa') && name.includes('heo hong'))
    return 'Hình heo hồng hợp với người thích phụ kiện dễ thương, có thể treo lên balô.';
  if (name.includes('moc khoa'))
    return gift
      ? 'Món quà nhỏ dễ dùng hằng ngày, không cần đoán size.'
      : 'Bạn có thể gắn lên túi để tạo điểm nhấn nhỏ.';
  if (matchesKind(name, 'thú bông'))
    return 'Hợp với người thích những món dễ thương để trang trí góc riêng.';
  if (name.includes('tui'))
    return name.includes('hoa')
      ? 'Họa tiết hoa tạo điểm nhấn cho váy hoặc áo trơn.'
      : 'Dễ phối với áo trắng và quần jeans, cũng tiện làm quà khi chưa rõ size.';
  if (name.includes('khan'))
    return gift
      ? 'Khăn dễ tặng khi bạn chưa biết size áo của người nhận.'
      : 'Bạn có thể quàng ngoài áo khoác trơn để tạo lớp màu ở cổ.';
  if (name.includes('mu '))
    return name.includes('xanh reu')
      ? 'Xanh rêu phối hài hòa với nâu đất hoặc kem.'
      : /\bbe\b/.test(name)
        ? 'Tông be giúp làm sáng bộ đồ tối màu mà vẫn giữ vẻ tối giản.'
        : 'Bạn có thể phối với hoodie hoặc áo khoác cho phong cách năng động.';
  if (name.includes('gang tay'))
    return 'Hợp cho những hôm đi ngoài trời lạnh, đặc biệt khi đã có khăn và mũ.';
  if (name.includes('tat len'))
    return 'Phối cùng giày thấp cổ để lộ một chút viền tất.';
  if (name.includes('ao len'))
    return 'Bạn có thể mặc cùng quần jeans hoặc chân váy trơn. Nên kiểm tra size trước khi chọn.';
  if (name.includes('soi'))
    return 'Hợp với người thích tự tay đan móc và phối màu.';
  return '';
}

export const money = (value: number) =>
  new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 0 }).format(value) +
  'đ';

export function noBudgetMatch(
  query: string,
  amount: number,
  strict: boolean,
  prices: number[],
  more = false,
): ChatAnswer {
  const target = (strict ? 'dưới ' : 'trong ngân sách ') + money(amount);
  const closest = prices.filter((price) =>
    strict ? price >= amount : price > amount,
  );
  const hint = closest.length
    ? ' Mẫu ' +
      query +
      ' gần mức này nhất mình tìm thấy có giá ' +
      money(Math.min(...closest)) +
      '.'
    : '';
  return {
    reply:
      'Mình chưa tìm thấy ' +
      query +
      (more ? ' nào khác ' : ' ') +
      target +
      '.' +
      hint +
      (closest.length
        ? ' Bạn muốn tăng ngân sách để xem mẫu đó hay đổi loại sản phẩm?'
        : ' Bạn muốn xem loại sản phẩm khác cùng tầm giá không?'),
    productIds: [],
  };
}

// The model can personalize the introduction, not quote stock, price or policies.
export function groundedIntro(
  text: string,
  name: string,
  description: string,
  request: string,
) {
  const advice = guidance.get(name);
  const s = normalized(text);
  if (
    text.length > 190 ||
    text.length < 24 ||
    /[0-9₫$%:/@\n?]/.test(text) ||
    /\b(gia|dong|tien|trieu|nghin|ngan|re hon|dat hon|con hang|het hang|ton kho|size|mau|kich co|bao hanh|hoan|doi tra|ship|giao|mien phi|khuyen mai|dat hang|chac chan|cam ket|dam bao|an toan|khong xu|chat lieu|nguyen chat|nhan tin|lien he)\b/.test(
      s,
    )
  )
    return;
  const words = (v: string) =>
    new Set(
      normalized(v)
        .split(' ')
        .filter(
          (w) =>
            w.length > 1 &&
            !/^(ban|cua|minh|voi|hop|cho|san|pham|mot|roi|nhung|cung|rat|khi|nen|nay|lam|cac|mau|shop|hay|mon|thi|nay|co|the)$/.test(
              w,
            ),
        ),
    );
  const facts = words(
    [name, description, advice?.tags, advice?.reason].join(' '),
  );
  const needs = words(request);
  const terms = [...words(text)];
  if (
    terms.filter((w) => facts.has(w)).length >= 3 &&
    terms.some((w) => needs.has(w))
  )
    return text.trim();
}

export function variantLabel(v: {
  name: string;
  color?: string | null;
  size?: string | null;
}) {
  const attrs = [v.color, v.size].filter(Boolean);
  return attrs.length ? attrs.join(' · ') : v.name;
}
export function presentProductAnswer(
  answer: ChatAnswer,
  products: ChatProductCard[],
  productLookup: boolean,
  faq: { question: string; answer: string }[],
  introText?: string,
): ChatAnswer {
  const hasPriceClaim =
    /\d[\d.,\s]*(?:đ|₫|vnd|đồng|nghìn|ngàn|triệu|k\b)/iu.test(answer.reply);
  const promise =
    /\b(bao hanh|sua chua|nhan sua|sua mien phi|cam ket|dam bao|chac chan|hoan tien|doi tra|mien phi|giao trong|sua tai|den cua hang|mang .*den shop)\b/.test(
      normalized(answer.reply),
    );
  if (!productLookup && !answer.productIds.length && !hasPriceClaim && !promise)
    return answer;
  const approvedFaq = [
    ...new Map(faq.map((item) => [item.question, item])).values(),
  ].slice(0, 2);
  if (!productLookup && !answer.productIds.length)
    return {
      reply: approvedFaq.length
        ? approvedFaq
            .map((item) => item.question + '\n' + item.answer)
            .join('\n\n')
        : 'Mình chưa có dữ liệu đã xác minh để trả lời yêu cầu này. Bạn vui lòng liên hệ Trung tâm hỗ trợ nhé.',
      productIds: [],
    };
  const advising =
    answer.mode && answer.mode !== 'detail' && answer.mode !== 'clarify';
  const usedReasons = new Set<string>();
  const lines = products.map((product, index) => {
    const price =
      product.price === product.maxPrice
        ? money(product.price)
        : money(product.price) + ' – ' + money(product.maxPrice);
    const variants = product.variants
      .slice(0, 3)
      .map(
        (variant: ChatProductCard['variants'][number]) =>
          variantLabel(variant) + ': ' + money(variant.price),
      )
      .join('; ');
    if (advising) {
      const saving =
        index &&
        product.maxPrice !== products[0].price &&
        product.maxPrice === product.price &&
        products[0].price === products[0].maxPrice
          ? (product.price < products[0].price
              ? ' Bạn tiết kiệm '
              : ' Giá cao hơn ') +
            money(Math.abs(products[0].price - product.price)) +
            ' so với món đầu.'
          : '';
      const advice = reason(product, answer.mode === 'gift');
      const uniqueAdvice =
        (index === 0 && introText) || usedReasons.has(advice) ? '' : advice;
      usedReasons.add(advice);
      return [product.name + ' — ' + price, (uniqueAdvice + saving).trim()]
        .filter(Boolean)
        .join('\n');
    }
    return (
      product.name +
      ' — ' +
      price +
      '.\nPhân loại còn hàng: ' +
      variants +
      (product.variants.length > 3
        ? '; xem thêm trong chi tiết sản phẩm.'
        : '.')
    );
  });
  const question =
    followUp[answer.ask ?? (answer.mode === 'gift' ? 'recipient' : 'none')];
  const intro =
    answer.mode === 'alternative'
      ? 'Mình đổi sang gợi ý này nhé.'
      : answer.mode === 'compare'
        ? 'Mình so sánh các mẫu bạn hỏi nhé.'
        : answer.mode === 'gift'
          ? lines.length > 1
            ? 'Mình gợi ý vài món làm quà.'
            : 'Mình chọn món này để làm quà.'
          : 'Mình gợi ý bạn xem thử những mẫu sau.';
  const reply = lines.length
    ? [
        introText || intro,
        ...lines,
        advising
          ? question
          : 'Bấm vào sản phẩm để xem chi tiết và chọn phân loại.',
      ]
        .filter(Boolean)
        .join('\n\n')
    : answer.mode === 'clarify' && question
      ? question
      : 'Mình chưa có sản phẩm phù hợp để gợi ý trong các mẫu vừa kiểm tra. ' +
        (question ||
          'Bạn muốn giữ nguyên loại sản phẩm hay xem thêm mẫu khác cùng tầm giá?');
  return {
    reply:
      reply +
      approvedFaq
        .map((item) => '\n\n' + item.question + '\n' + item.answer)
        .join(''),
    productIds: products.map((product) => product.id),
  };
}
