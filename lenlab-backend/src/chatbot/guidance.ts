// Attach editorial advice only to matching live titles. Never supply prices or stock here.
const entries: [string, string, string][] = [
  [
    'Ghim đánh dấu mũi nhiều màu',
    'đan móc, người mới, đếm vòng',
    'Bạn mới móc thú có thể kẹp ghim vào mũi đầu để dễ nhận ra lúc hết vòng.',
  ],
  [
    'Thỏ bông quàng khăn hồng',
    'quà sinh nhật, bàn học, dễ thương',
    'Đôi tai dài và khăn hồng hợp để tặng người thích trang trí góc học tập.',
  ],
  [
    'Gấu bông quàng khăn xanh',
    'quà tốt nghiệp, bàn làm việc, thú bông',
    'Dáng gấu ngồi với khăn xanh hợp để đặt cạnh sách hoặc làm quà tốt nghiệp.',
  ],
  [
    'Sợi milk cotton màu phấn 50 g',
    'tập móc, hoa len, thú mini',
    'Hai tông màu phấn dễ phối khi bạn tập móc hoa hoặc làm thú nhỏ.',
  ],
  [
    'Áo khoác len vặn thừng',
    'cardigan, mặc nhiều lớp, đi làm',
    'Cổ chữ V và hàng cúc giúp bạn dễ khoác ngoài áo thun khi đi làm.',
  ],
  [
    'Kim móc len cán gỗ',
    'người mới học móc, dụng cụ, tập móc',
    'Nếu mới tập móc, bạn nên đối chiếu cỡ kim với gợi ý trên nhãn cuộn sợi.',
  ],
  [
    'Túi đựng điện thoại đeo chéo',
    'đi dạo, rảnh tay, đựng điện thoại',
    'Dây đeo chéo giúp bạn rảnh tay khi đi dạo. Nhớ so kích thước túi với điện thoại.',
  ],
  [
    'Móc khóa hoa hướng dương',
    'quà tốt nghiệp, treo balo, hoa vàng',
    'Bông hướng dương vàng làm điểm nhấn trên balô tối màu, hợp làm quà chúc mừng.',
  ],
  [
    'Mũ móc vành lượn sóng',
    'du lịch, đi biển, váy hoa',
    'Vành lượn sóng hợp với váy mùa hè. Bạn nên đo vòng đầu trước khi chọn cỡ.',
  ],
  [
    'Túi rút móc hoa nổi',
    'đựng tai nghe, quà nhỏ, dây rút',
    'Miệng túi rút gọn hợp để gom tai nghe và đồ nhỏ trong túi xách.',
  ],
  [
    'Túi đeo vai hoa cúc',
    'đi cà phê, nữ tính, đeo vai',
    'Hoa cúc trắng trên nền kem dễ phối với váy trơn khi đi cà phê.',
  ],
  [
    'Móc khóa dâu tây',
    'trái cây, treo balo, quà bạn bè',
    'Quả dâu đỏ giúp bạn dễ nhận ra chùm chìa khóa trong túi.',
  ],
  [
    'Móc khóa heo hồng',
    'quà dễ thương, treo balo, con vật',
    'Hình heo hồng hợp với người thích phụ kiện ngộ nghĩnh để treo balô.',
  ],
  [
    'Túi móc màu nâu đất',
    'vintage, đi chơi, tông đất',
    'Các ô hoa kem trên nền nâu hợp với trang phục màu đất hoặc quần jeans.',
  ],
  [
    'Mũ len xanh rêu',
    'đi lạnh, phối nâu, xanh rêu',
    'Màu xanh rêu đi cùng áo khoác nâu hoặc kem rất hài hòa.',
  ],
  [
    'Áo len xanh đậm',
    'tối giản, đi làm, dài tay',
    'Áo xanh đậm dễ phối với quần sáng màu đi làm. Bạn nên kiểm tra số đo trước khi đặt.',
  ],
  [
    'Tất len cổ cao',
    'giữ ấm chân, giày thấp cổ, xám than',
    'Đi cùng giày thấp cổ sẽ để lộ phần gân xám than ở cổ tất.',
  ],
  [
    'Mũ len màu be phong cách Hàn Quốc',
    'phong cách Hàn, tối giản, tông be',
    'Vành gập rộng màu be giúp làm sáng bộ đồ tối màu.',
  ],
  [
    'Móc khóa cà rốt mini',
    'treo balo, quà nhỏ, màu cam',
    'Cà rốt màu cam nổi bật trên balô trơn, hợp làm quà nhỏ không cần chọn size.',
  ],
  [
    'Khăn len Merino thủ công',
    'giữ ấm cổ, quà cho bố mẹ, du lịch',
    'Bạn có thể quàng khăn ngoài áo khoác trơn khi đi vùng lạnh, không cần biết size áo người nhận.',
  ],
  [
    'Túi tote len hoa cúc',
    'đi học, túi vai, họa tiết hoa',
    'Hai quai dài và hàng hoa cúc nhiều màu hợp với áo thun trơn khi đi học.',
  ],
  [
    'Combo sợi len loang màu pastel',
    'đan khăn, phối màu, người thích đan len',
    'Tông pastel loang màu hợp với người muốn tự đan khăn sọc.',
  ],
  [
    'Cừu bông len thủ công cỡ L',
    'trang trí phòng, quà sinh nhật, thú bông',
    'Cừu trắng cỡ L hợp làm điểm nhấn trên ghế hoặc ở góc phòng.',
  ],
  [
    'Khăn len cashmere mùa thu',
    'giữ ấm cổ, đi Đà Lạt, màu be',
    'Khăn be nhạt dễ phối với áo khoác sẫm khi đi Đà Lạt.',
  ],
  [
    'Túi móc màu kem có quai xách',
    'đi tiệc, cầm tay, thanh lịch',
    'Quai xách và đáy bo tròn hợp với váy liền khi bạn muốn cầm túi trên tay.',
  ],
  [
    'Găng tay len đan xám nhạt',
    'giữ ấm tay, đi lạnh, tay áo',
    'Phần cổ tay dài có thể luồn vào tay áo để che khoảng hở khi trời lạnh.',
  ],
  [
    'Găng tay len xám đậm',
    'giữ ấm tay, trung tính, mùa đông',
    'Tông xám đậm dễ phối với áo khoác và khăn màu trung tính.',
  ],
  [
    'Áo len cổ lọ đan tay',
    'giữ ấm cổ, áo cổ cao, mùa lạnh',
    'Cổ gập che vùng cổ khi trời lạnh. Bạn nên chọn màu và size cùng lúc.',
  ],
  [
    'Mũ len beanie trắng',
    'mũ trắng, phối đồ, đi chơi',
    'Màu trắng tạo điểm sáng khi phối cùng áo khoác đen hoặc xanh đậm.',
  ],
  [
    'Mũ len beanie xám',
    'mũ xám, trung tính, đi học',
    'Gân to và màu xám hợp với hoodie hoặc áo khoác đi học.',
  ],
];
export const guidance = new Map(
  entries.map(([title, tags, reason]) => [title, { tags, reason }]),
);
export const careFaq = [
  {
    id: 'care-1',
    question: 'Nên phơi áo len thế nào để không bị giãn?',
    answer:
      'Nếu nhãn cho phép giặt nước, hãy thấm bớt nước bằng khăn, chỉnh lại dáng rồi trải ngang nơi thoáng. Tránh treo áo khi còn nặng nước.',
    keywords: ['phơi áo len', 'phơi đồ len'],
    category: 'products',
  },
  {
    id: 'care-2',
    question: 'Có nên dùng máy sấy cho đồ len?',
    answer:
      'Hãy kiểm tra ký hiệu trên nhãn. Nếu chưa rõ sản phẩm có chịu được máy sấy hay không, bạn nên để khô tự nhiên trên mặt phẳng.',
    keywords: ['sấy đồ len', 'sấy áo len'],
    category: 'products',
  },
  {
    id: 'care-3',
    question: 'Cất áo len lâu ngày thế nào?',
    answer:
      'Để áo khô hẳn, gấp gọn và cất ở nơi khô thoáng. Treo lâu trên móc có thể làm vai áo bị kéo giãn.',
    keywords: ['cất áo len', 'bảo quản áo len'],
    category: 'products',
  },
  {
    id: 'care-4',
    question: 'Làm sao xử lý chỗ len bị xù?',
    answer:
      'Trải phẳng món đồ và thử dụng cụ lấy xù ở góc khuất trước. Tránh giật phần xù vì có thể kéo theo sợi đan.',
    keywords: ['xử lý len bị xù', 'tẩy xù len'],
    category: 'products',
  },
  {
    id: 'care-5',
    question: 'Làm gì khi áo len bị móc sợi?',
    answer:
      'Đừng kéo hoặc cắt đoạn sợi nhô ra. Nếu chưa biết cách đưa vòng sợi trở lại mặt trong, hãy gửi ảnh cho shop để được hướng dẫn.',
    keywords: ['áo len bị móc sợi', 'áo len bị rút sợi'],
    category: 'products',
  },
  {
    id: 'care-6',
    question: 'Có nên vắt xoắn khăn len không?',
    answer:
      'Nếu được phép giặt tay, hãy ép nhẹ nước ra rồi cuộn trong khăn sạch để thấm. Vắt xoắn dễ làm biến dạng món đồ.',
    keywords: ['vắt khăn len', 'vắt áo len'],
    category: 'products',
  },
  {
    id: 'care-7',
    question: 'Vệ sinh túi móc thế nào?',
    answer:
      'Lấy hết đồ ra, xem nhãn và thử làm sạch ở chỗ khuất trước. Nếu được phép lau ẩm, hãy thấm nhẹ vết bẩn rồi chỉnh lại dáng túi khi phơi.',
    keywords: ['vệ sinh túi móc', 'làm sạch túi len'],
    category: 'products',
  },
  {
    id: 'care-8',
    question: 'Vệ sinh thú bông len thế nào?',
    answer:
      'Kiểm tra nhãn và các chi tiết đính kèm trước. Nếu chưa rõ có thể giặt ngập nước hay không, hãy hỏi shop về mẫu cụ thể. Để phần ruột khô hẳn trước khi cất.',
    keywords: ['vệ sinh thú bông', 'giặt thú bông'],
    category: 'products',
  },
  {
    id: 'care-9',
    question: 'Đo vòng đầu để chọn mũ thế nào?',
    answer:
      'Vòng thước dây ngang trán, phía trên tai và qua phần rộng nhất sau đầu. So số đo với khoảng centimet của từng phân loại mũ.',
    keywords: ['đo vòng đầu', 'đo size mũ'],
    category: 'products',
  },
  {
    id: 'care-10',
    question: 'Chọn cỡ áo khi mua online thế nào?',
    answer:
      'Đặt chiếc áo vừa người lên mặt phẳng, đo ngang ngực, dài áo và tay áo. Gửi số đo cùng tên mẫu cho shop nếu chưa có bảng kích thước.',
    keywords: ['đo áo len', 'so size áo'],
    category: 'products',
  },
  {
    id: 'care-11',
    question: 'Làm sao biết túi có vừa điện thoại?',
    answer:
      'Đo điện thoại cả ốp rồi so với kích thước lòng túi và miệng túi. Nếu trang sản phẩm chưa ghi, hãy nhắn shop tên mẫu và số đo.',
    keywords: ['túi có vừa điện thoại', 'đo túi điện thoại'],
    category: 'products',
  },
  {
    id: 'care-12',
    question: 'Mới học móc len nên bắt đầu từ đâu?',
    answer:
      'Bạn có thể tập móc một miếng lót cốc nhỏ. Chuẩn bị sợi trơn sáng màu, kim phù hợp với nhãn sợi và ghim đánh dấu mũi.',
    keywords: ['mới học móc len', 'bắt đầu học móc'],
    category: 'products',
  },
  {
    id: 'care-13',
    question: 'Chọn cỡ kim móc theo sợi thế nào?',
    answer:
      'Bắt đầu với cỡ kim ghi trên nhãn sợi rồi móc thử một ô nhỏ. Nếu mũi quá chặt, thử tăng cỡ kim. Nếu quá thưa, thử giảm cỡ kim.',
    keywords: ['chọn cỡ kim móc', 'chọn kim theo sợi'],
    category: 'products',
  },
  {
    id: 'care-14',
    question: 'Ghim đánh dấu mũi dùng để làm gì?',
    answer:
      'Kẹp ghim vào mũi đầu vòng hoặc vị trí tăng giảm. Khi móc hết vòng, chuyển ghim lên mũi đầu của vòng tiếp theo.',
    keywords: ['ghim đánh dấu mũi dùng', 'ghim mũi để làm gì'],
    category: 'products',
  },
  {
    id: 'care-15',
    question: 'Đan len và móc len khác nhau thế nào?',
    answer:
      'Đan thường dùng hai đầu kim giữ nhiều mũi cùng lúc. Móc thường dùng một kim có đầu móc. Hãy xem mẫu hướng dẫn yêu cầu dụng cụ nào trước khi mua.',
    keywords: ['đan len và móc len', 'phân biệt đan và móc'],
    category: 'products',
  },
  {
    id: 'care-16',
    question: 'Vì sao cần đan thử một ô nhỏ?',
    answer:
      'Ô thử giúp bạn so số mũi và số hàng với mẫu hướng dẫn trước khi làm cả món. Dùng đúng sợi và cỡ kim dự định dùng cho sản phẩm.',
    keywords: ['đan thử một ô', 'móc thử một ô'],
    category: 'products',
  },
  {
    id: 'care-17',
    question: 'Vì sao cùng mã màu sợi vẫn có thể lệch tông?',
    answer:
      'Các lô nhuộm có thể lệch tông nhẹ. Nếu cần nhiều cuộn cho cùng một món, hãy nhờ shop kiểm tra mã lô trước khi đặt.',
    keywords: ['lệch màu sợi', 'lô nhuộm'],
    category: 'products',
  },
  {
    id: 'care-18',
    question: 'Đọc nhãn cuộn len như thế nào?',
    answer:
      'Hãy tìm thành phần sợi, chiều dài, khối lượng, cỡ kim gợi ý, mã màu và hướng dẫn chăm sóc. Hai cuộn cùng khối lượng có thể dài khác nhau.',
    keywords: ['đọc nhãn len', 'đọc nhãn cuộn len'],
    category: 'products',
  },
  {
    id: 'care-19',
    question: 'Vì sao ảnh sản phẩm có thể khác màu thực tế?',
    answer:
      'Ánh sáng lúc chụp và màn hình có thể làm màu trông khác đi. Hãy kiểm tra tên màu của phân loại và nhắn shop nếu cần đối chiếu một tông cụ thể.',
    keywords: ['màu trên ảnh', 'màu thực tế'],
    category: 'products',
  },
  {
    id: 'care-20',
    question: 'Vì sao chọn màu rồi không chọn được size?',
    answer:
      'Mỗi màu có thể có các kích thước và lượng hàng khác nhau. Thử đổi màu hoặc chọn lại size để xem tổ hợp còn bán.',
    keywords: ['không chọn được size', 'không chọn được kích thước'],
    category: 'products',
  },
];
export function additionalFaq(existing: { question: string }[]) {
  const titles = new Set(existing.map((r) => r.question.trim().toLowerCase()));
  return careFaq.filter((r) => !titles.has(r.question.toLowerCase()));
}
