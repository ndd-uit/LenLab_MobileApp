import type { ChatAnswer } from './chatbot-context.js';
import type { ChatProductCard } from './chatbot-context.js';

const money = (value: number) =>
  new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 0 }).format(value) +
  'đ';

/** Product claims are rendered from the freshly read database, never copied from model prose. */
export function presentProductAnswer(
  answer: ChatAnswer,
  products: ChatProductCard[],
  productLookup: boolean,
  faq: { question: string; answer: string }[],
): ChatAnswer {
  const hasPriceClaim =
    /\d[\d.,\s]*(?:đ|₫|vnd|đồng|nghìn|ngàn|triệu|k\b)/iu.test(answer.reply);
  if (!productLookup && !answer.productIds.length && !hasPriceClaim)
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
        : 'Mình chưa có dữ liệu đã xác minh để trả lời số tiền này. Bạn vui lòng liên hệ Trung tâm hỗ trợ nhé.',
      productIds: [],
    };
  const lines = products.map((product) => {
    const price =
      product.price === product.maxPrice
        ? money(product.price)
        : money(product.price) + ' – ' + money(product.maxPrice);
    const variants = product.variants
      .slice(0, 3)
      .map(
        (variant: { name: string; price: number }) =>
          String(variant.name) + ': ' + money(variant.price),
      )
      .join('; ');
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
  const reply = lines.length
    ? 'Bạn có thể tham khảo:\n\n' +
      lines.join('\n\n') +
      '\n\nBấm vào sản phẩm để xem chi tiết và chọn phân loại.'
    : 'Mình chưa có sản phẩm phù hợp để gợi ý. Bạn thử đổi loại sản phẩm, khoảng giá hoặc liên hệ Trung tâm hỗ trợ nhé.';
  return {
    reply:
      reply +
      approvedFaq
        .map((item) => '\n\n' + item.question + '\n' + item.answer)
        .join(''),
    productIds: products.map((product) => product.id),
  };
}
