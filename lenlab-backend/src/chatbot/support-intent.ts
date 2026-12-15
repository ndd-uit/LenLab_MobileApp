import { normalized } from './chatbot-context.js';

// The customer checkout determines the available methods, not a retrieved QR article.
export function checkoutMethods(message: string) {
  const s = normalized(message);
  // Leave issues with existing orders and transfers to the specific support flows.
  if (
    /\b(da dat|dat roi|da chuyen|da thanh toan|tru tien|chuyen roi|ck xong|chuyen khoan roi|cho xac nhan|het han|het gio|qua han|loi|nham|hoan tien|huy|doi sang|doi phuong thuc|phi cod|phi ship|ma don|don cod|kiem hang|dong kiem|voucher|ma giam gia)\b/.test(s)
  ) return;

  const cash =
    /\b(cod|tien mat|thu ho|cash on delivery|tra sau|tra tien sau)\b/.test(s) ||
    /\b(thanh toan|tra tien|tra) (luc |khi |sau khi |khi duoc )?(nhan|giao) hang\b/.test(s) ||
    /\b(nhan hang|nhan duoc hang|giao hang) (xong |roi |moi |thi |truoc |sau do )*(tra tien|thanh toan|tra sau)\b/.test(s);
  const options =
    /\b(phuong thuc|hinh thuc|cach|lua chon) (thanh toan|tra tien)\b/.test(s) ||
    /\b(thanh toan|tra tien) (nhu the nao|the nao|sao|kieu gi|bang gi|ra sao|kieu nao|qua dau)\b/.test(s) ||
    /\b(bat buoc( phai)?|phai|chi( nhan| cho)?) (chuyen khoan|thanh toan truoc|tra truoc|ck)\b/.test(s) ||
    /\b(co can|can) (thanh toan|tra tien|chuyen khoan|ck) truoc\b/.test(s) ||
    /^(thanh toan|tra tien|pttt)$/.test(s);
  if (!cash && !options) return;
  return {
    answer:
      'LENLAB hỗ trợ thanh toán khi nhận hàng (COD) và chuyển khoản ngân hàng bằng mã QR. ' +
      'Nếu muốn trả tiền mặt cho người giao hàng, bạn chọn “Thanh toán khi nhận hàng” ở màn Tổng quan đơn hàng trước khi đặt nhé.',
  };
}

// Service and safety questions take precedence over a product noun in the request.
export function supportIntent(
  message: string,
  faq: { question: string; answer: string }[],
) {
  const s = normalized(message);
  const find = (phrase: string) =>
    faq.find((q) => normalized(q.question).includes(phrase));
  if (/\b(freeship|mien phi van chuyen|ma ship|ma van chuyen)\b/.test(s))
    return {
      answer:
        'Mình chưa xác minh được mã miễn phí vận chuyển cho đơn này. Bạn mở Ví voucher và xem điều kiện áp dụng ở bước thanh toán trước khi đặt nhé.',
    };
  if (
    /\b(nick khac|tai khoan khac|khong thay don|ko thay don|mat don)\b/.test(s)
  )
    return (
      find('xem trang thai don hang') ?? {
        answer:
          'Đăng nhập đúng tài khoản dùng để đặt hàng rồi mở Đơn hàng của tôi. Nếu vẫn chưa thấy đơn, hãy liên hệ Trung tâm hỗ trợ.',
      }
    );
  if (
    /\b(dat nham|doi mau|doi size|doi dia chi|sua don)\b/.test(s) &&
    /\b(thanh toan roi|da thanh toan|don hang|dat roi|trong chat)\b/.test(s)
  )
    return {
      answer:
        'Mình chưa thể sửa đơn qua cuộc trò chuyện này. Bạn mở chi tiết đơn, chọn Hỗ trợ và gửi mã đơn cùng nội dung cần đổi để shop kiểm tra trước khi giao nhé.',
    };
  if (
    /\b(dam bao|kip|chac chan|muon nhat)\b/.test(s) &&
    /\b(dat|gui|nhan hang|giao)\b/.test(s) &&
    /\b(thu |cuoi tuan|hom nay|ngay mai|truoc ngay)/.test(s)
  )
    return (
      find('thoi gian giao hang') ?? {
        answer:
          'Mình chưa thể đảm bảo ngày giao. Bạn gửi khu vực nhận hàng và ngày cần nhận qua Trung tâm hỗ trợ để shop kiểm tra nhé.',
      }
    );
  if (
    /\b(ao|khan|do len)\b/.test(s) &&
    /\b(bi co|co rut|teo lai|co lai)\b/.test(s) &&
    /\b(giat|nong|keo|say)\b/.test(s)
  )
    return {
      answer:
        'Bạn đừng kéo mạnh khi đồ còn ướt vì dễ làm biến dạng sợi. Hãy xem nhãn chăm sóc, thấm nhẹ nước và trải phẳng, chỉnh dáng nhẹ nhàng. Mình không thể đảm bảo sản phẩm sẽ trở lại kích thước ban đầu.',
    };
  if (
    /\b(xu|noi long|noi soi)\b/.test(s) &&
    /\b(co xat|co vao|quai|deo|ma sat)\b/.test(s)
  )
    return find('xu long khong');
  if (
    /\b(len|soi|cuon)\b/.test(s) &&
    /\b(cung ten mau|cung ma|khac lo|dot sau)\b/.test(s) &&
    /\b(lech|mua them|dat them|mau sac)\b/.test(s)
  )
    return find('cung ma mau soi');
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
