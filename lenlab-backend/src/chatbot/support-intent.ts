import { normalized } from './chatbot-context.js';

// Service and safety questions take precedence over a product noun in the request.
export function supportIntent(
  message: string,
  faq: { question: string; answer: string }[],
) {
  const s = normalized(message);
  const find = (phrase: string) =>
    faq.find((q) => normalized(q.question).includes(phrase));
  if (
    /\b(moi tap|moi hoc)\b/.test(s) &&
    /\b(khan dai|mon ngan|lam gi truoc)\b/.test(s)
  )
    return find('moi hoc moc len');
  if (
    /\b(thu cong|dan|moc|len|cardigan)\b/.test(s) &&
    /\b(het may cuon|bao nhieu cuon|may cuon la du)\b/.test(s)
  )
    return {
      answer:
        'Chưa thể chốt số cuộn chỉ từ cân nặng. Bạn cần kích thước thành phẩm, mẫu đan và số mét sợi mỗi cuộn. Hãy gửi mẫu và số đo qua Trung tâm hỗ trợ để shop tư vấn nhé.',
    };
  const support =
    'Bạn hãy liên hệ Trung tâm hỗ trợ để shop kiểm tra trước nhé.';
  if (
    /\b(tra hang|gui tra|gui lai hang|doi tra|tra lai shop|bao shop truoc)\b/.test(
      s,
    )
  )
    return find('chinh sach doi tra') ?? { answer: support };
  if (
    /\b(chuyen|ck|chuyen khoan)\b/.test(s) &&
    /\b(nham|sai|thieu)\b/.test(s) &&
    /\b(noi dung|so tien|ma don)\b/.test(s)
  )
    return {
      answer:
        'Bạn đừng chuyển thêm lần nữa. Hãy gửi mã đơn và thời gian giao dịch qua Trung tâm hỗ trợ để shop đối soát.',
    };
  if (/\bqr\b/.test(s) && /\b(het gio|qua han|het han|anh cu)\b/.test(s))
    return {
      answer:
        'Bạn đừng chuyển tiền theo mã QR đã hết hạn. Mở chi tiết đơn và kiểm tra trạng thái thanh toán trước. Nếu không có mã còn hiệu lực, hãy nhắn Trung tâm hỗ trợ kèm mã đơn.',
    };
  if (
    /\b(tru tien|chuyen roi|ck xong|chuyen khoan roi)\b/.test(s) &&
    /\b(cho|quet lai|lan nua|chua|khong thay)\b/.test(s)
  )
    return find('da chuyen khoan');
  if (
    /\b(giao|ship)\b/.test(s) &&
    /\b(giao nhanh|hoa toc|\d+ (?:tieng|gio)|dam bao|kip)\b/.test(s)
  )
    return {
      answer:
        'Mình chưa xác nhận được thời gian giao đến địa chỉ của bạn. Bạn hãy gửi khu vực nhận hàng và thời điểm cần nhận cho Trung tâm hỗ trợ để shop kiểm tra thời gian và phí giao hàng.',
    };
  if (
    /\b(an toan|ngam duoc|cho vao mieng)\b/.test(s) &&
    /\b(em be|be|so sinh|tre nho)\b/.test(s)
  )
    return {
      answer:
        'Mình chưa có xác nhận sản phẩm an toàn cho bé ngậm. Không nên cho bé ngậm khi chưa xác minh độ tuổi sử dụng, chất liệu và các chi tiết nhỏ. ' +
        support,
    };
  if (
    /\b(theu ten|in ten|chart|so do moc|ban huong dan rieng|dat theo mau)\b/.test(
      s,
    )
  )
    return {
      answer:
        'Danh mục hiện liệt kê sản phẩm có sẵn. Mình chưa xác minh được ' +
        (s.includes('chart') || s.includes('so do moc')
          ? 'shop có bán hướng dẫn móc riêng hay không. '
          : 'dịch vụ làm theo yêu cầu. ') +
        support,
    };
  if (/\btui\b/.test(s) && /\b(chiu noi|chiu luc|tai trong|laptop)\b/.test(s))
    return {
      answer:
        'Cần kiểm tra kích thước lòng túi, miệng túi và sức chịu tải của quai. Mình chưa thể đảm bảo túi đựng vừa hoặc chịu được trọng lượng đó. ' +
        support,
    };
  if (/\b(iphone|dien thoai)\b/.test(s) && /\b(vua|lot|dut|op day)\b/.test(s))
    return find('tui co vua dien thoai');
  if (
    /\b(ao|cardigan)\b/.test(s) &&
    /\b(vai rong|vai .*rong|\d+ ?ky|\d+ ?kg|\dm\d+)\b/.test(s) &&
    /\b(co nao|size|mac vua|chon co)\b/.test(s)
  )
    return find('chon co ao');
  if (
    /\b(tui|ao|len)\b/.test(s) &&
    /\b(ban chai|cha manh)\b/.test(s) &&
    /\b(dinh|ban|giat|lau)\b/.test(s)
  ) {
    const tip = find(s.includes('tui') ? 've sinh tui moc' : 'huong dan giat');
    return {
      answer:
        'Bạn tránh chà mạnh vì dễ làm xù và biến dạng sợi. ' +
        (tip?.answer ?? support),
    };
  }
  if (
    /\b(giam gia|voucher|ma giam)\b/.test(s) &&
    /\b(dung lai|dung hom qua|da dung|dung roi)\b/.test(s)
  )
    return {
      answer:
        'Mỗi tài khoản chỉ dùng mỗi mã một lần. Bạn kiểm tra lượt còn lại và hạn dùng trong Ví voucher nhé.',
    };
}
