// Interpret concrete uses, not just product names. Look up actual stock separately.
export type Need = {
  query: string;
  reason: string;
  filter?: RegExp;
  color?: RegExp;
  avoid?: RegExp;
  largest?: boolean;
};
export function shoppingNeed(t: string): Need | undefined {
  if (
    /\b(doi tra|giat|giao hang|an toan|huong dan|may cm|vong dau|size|bao nhieu cai|da dat|khong mua)\b/.test(
      t,
    )
  )
    return;
  if (
    /\b(qua bi mat|boc tham|doi qua ngau nhien|secret santa|qua khong can size)\b/.test(
      t,
    )
  )
    return {
      query: 'móc khóa',
      reason:
        'Dễ treo lên balô hoặc chìa khóa, không cần biết kích cỡ người nhận.',
    };
  if (/\b(om ngu|om khi ngu|thu de om|mem de om)\b/.test(t))
    return {
      query: 'thú bông',
      largest: true,
      reason:
        'Mình ưu tiên thú bông cỡ lớn để ôm. Bạn xem kích thước trên thẻ trước khi chọn nhé.',
    };
  if (
    /\b(sang mau|mau sang|bot toi|do toi)\b/.test(t) &&
    /\b(do den|mac den|dam den|vay den)\b/.test(t)
  )
    return {
      query: 'mũ',
      color: /\b(trang|kem|be)\b/,
      reason:
        'Mũ sáng màu tạo điểm nhấn tương phản với bộ đồ đen mà không cần đổi cả trang phục.',
    };
  if (
    /\b(day dan|thich dan|hay dan|me dan)\b/.test(t) &&
    /\b(tang|qua|du kim)\b/.test(t)
  )
    return {
      query: 'sợi',
      reason:
        'Sợi là nguyên liệu dùng được cho dự án đan tiếp theo. Bạn biết người nhận thường đan bằng cỡ kim nào không?',
    };
  if (/\b(lanh chan|giu am chan|sock|socks)\b/.test(t))
    return {
      query: 'tất len',
      reason: 'Tất cổ cao che cả mắt cá và giúp giữ ấm chân.',
    };
  if (
    /\b(tui be|tui nho|dung son|dung thoi son)\b/.test(t) &&
    /\b(son|chia khoa|tai nghe)\b/.test(t)
  )
    return {
      query: 'túi rút',
      reason: 'Túi rút gọn để gom son và những món nhỏ trong túi đi làm.',
    };
  if (/\b(mau tim|tim lilac)\b/.test(t) && /\b(tang|qua|hang ngay)\b/.test(t))
    return {
      query: 'túi',
      color: /\btim\b/,
      reason: 'Tông tím đúng sở thích, tiện mang những vật nhỏ hằng ngày.',
    };
  if (
    /\b(thich hoa|me hoa|hoa tuoi|hoa kho heo)\b/.test(t) &&
    /\b(tang|heo|chuc mung|tot nghiep|qua)\b/.test(t)
  )
    return {
      query: 'móc khóa',
      filter: /\bhoa\b/,
      reason: 'Hoa len giữ được lâu, có thể treo trên balô làm kỷ niệm.',
    };
  if (/\b(trai cay|hoa qua)\b/.test(t) && /\b(me|thich|moc khoa)\b/.test(t))
    return {
      query: 'móc khóa',
      filter: /\b(dau tay|cam|tao|chuoi|bo|dua hau|cherry|nho)\b/,
      reason:
        'Hình trái cây hợp sở thích của bạn ấy, lại dễ mang theo mỗi ngày.',
    };
  if (
    /\b(doi dau|mu doi|non doi)\b/.test(t) &&
    /\b(doi|lanh|da lat|di choi)\b/.test(t)
  )
    return {
      query: 'mũ len',
      reason: 'Mũ len hợp trời se lạnh. Giá dưới đây tính cho từng chiếc.',
    };
  if (/\b(ke sach|trang tri ke|trang tri ban)\b/.test(t))
    return {
      query: 'thú bông',
      reason:
        'Bạn có thể đặt thú bông cạnh sách để tạo điểm nhấn, nhớ đối chiếu chiều cao với ngăn kệ.',
    };
  if (/\b(mu|non)\b/.test(t) && /\b(co vanh|che nang|rong vanh)\b/.test(t))
    return {
      query: 'mũ',
      filter: /vanh/,
      reason: 'Phần vành giúp che nắng, khác với kiểu mũ len ôm sát đầu.',
    };
  if (/\btui\b/.test(t) && /\b(dam cuoi|du tiec|cam tay)\b/.test(t))
    return {
      query: 'túi',
      filter: /quai xach|cam tay/,
      reason: 'Quai xách gọn khi dự tiệc, màu kem dễ phối cùng váy tông ấm.',
    };
  if (
    /\btui\b/.test(t) &&
    /\b(dt|dien thoai)\b/.test(t) &&
    /\b(deo cheo|deo xeo|co nap|navy)\b/.test(t)
  )
    return {
      query: 'điện thoại',
      filter: /deo cheo/,
      color: t.includes('navy') ? /navy/ : undefined,
      avoid: /tote/,
      reason:
        'Dây đeo chéo giúp rảnh tay khi đi bộ. Bạn nên kiểm tra kích thước điện thoại cả ốp trước khi mua.',
    };
  if (
    /\b(gang|bao tay)\b/.test(t) &&
    /\b(duoi|dung lay|khong lay|ko lay|khong thich)\b/.test(t)
  )
    return {
      query: 'găng',
      color: t.includes('xam') ? /xam/ : undefined,
      avoid: /(?:dung lay|khong lay|ko lay|khong thich).*dam/.test(t)
        ? /\bdam\b/
        : undefined,
      reason: 'Bạn kiểm tra thêm độ vừa tay trong chi tiết sản phẩm nhé.',
    };
  if (/\bnon\b/.test(t) && /\b\d+k\b/.test(t))
    return { query: 'mũ', reason: 'Mẫu này nằm trong khoảng giá bạn muốn.' };
  if (
    /\b(beanie|mu len|mu|non)\b/.test(t) &&
    /\b(grey|gray|mu trang|mu len trang|beanie trang)\b/.test(t)
  )
    return {
      query: 'mũ',
      filter: t.includes('beanie') ? /beanie/ : undefined,
      color: /mu (?:len )?trang|beanie trang/.test(t) ? /trang/ : /xam|ghi/,
      reason: 'Tông trung tính dễ phối với áo mặc thường ngày.',
    };
  if (
    /\b(soi|len)\b/.test(t) &&
    /\b(tu doi mau|tu chuyen mau|khong can noi chi)\b/.test(t)
  )
    return {
      query: 'sợi',
      filter: /loang|chuyen mau/,
      reason: 'Sợi loang tạo chuyển sắc khi đan mà không cần nối từng màu.',
    };
}
