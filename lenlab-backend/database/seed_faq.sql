-- LENLAB · Dữ liệu FAQ cho trang Hỏi đáp Thường gặp và chatbot.
-- Mỗi ID đại diện cho một câu. Chạy lại sẽ giữ các chỉnh sửa và trạng thái ẩn.
WITH seed (id, category, question, answer, keywords) AS (
  VALUES
    ('83e83f61-32cb-4fa6-81d8-4c3b3ae10001'::uuid, 'products',
     'Len này có bị xù lông không?',
     'Ở những chỗ thường xuyên cọ xát như tay áo hoặc quai túi, bề mặt len có thể xù nhẹ theo thời gian. Bạn nên xem hướng dẫn chăm sóc của từng sản phẩm và tránh chà mạnh khi giặt.',
     ARRAY['xù lông', 'xù len']),
    ('83e83f61-32cb-4fa6-81d8-4c3b3ae10002', 'products',
     'Hướng dẫn giặt ủi sản phẩm?',
     'Hãy xem nhãn chăm sóc trước khi giặt. Với đồ len cho phép giặt tay, bạn nên bóp nhẹ trong nước mát, thấm nước bằng khăn rồi đặt nằm ngang để phơi. Nếu nhãn không ghi rõ có được ủi hay không, hãy hỏi shop trước khi ủi.',
     ARRAY['giặt len', 'giặt ủi']),
    ('83e83f61-32cb-4fa6-81d8-4c3b3ae10003', 'products',
     'Làm sao để chọn đúng size?',
     'Mở trang sản phẩm để xem các kích cỡ đang bán. Nếu còn phân vân giữa hai size, hãy gửi tên sản phẩm và số đo qua Trung tâm hỗ trợ để shop tư vấn trước khi bạn đặt.',
     ARRAY['chọn size', 'chọn kích cỡ']),
    ('83e83f61-32cb-4fa6-81d8-4c3b3ae10004', 'shipping',
     'Thời gian giao hàng bao lâu?',
     'Thời gian nhận hàng phụ thuộc vào địa chỉ và tình trạng xử lý đơn. Nếu đã đặt hàng, bạn có thể xem tiến độ trong Đơn hàng của tôi. Để hỏi ngày giao dự kiến cho một đơn cụ thể, hãy mở chi tiết đơn rồi chọn Hỗ trợ.',
     ARRAY['bao lâu nhận được hàng', 'thời gian giao hàng']),
    ('83e83f61-32cb-4fa6-81d8-4c3b3ae10005', 'orders',
     'Chính sách đổi trả thế nào?',
     'Nếu muốn đổi hoặc trả sản phẩm, hãy mở chi tiết đơn, chọn Hỗ trợ và cho shop biết sản phẩm nào cần xử lý cùng lý do. Shop sẽ kiểm tra trường hợp của bạn và hướng dẫn bước tiếp theo trước khi bạn gửi lại hàng.',
     ARRAY['đổi trả', 'trả sản phẩm']),
    ('83e83f61-32cb-4fa6-81d8-4c3b3ae10006', 'orders',
     'Tôi xem trạng thái đơn hàng ở đâu?',
     'Đăng nhập bằng tài khoản đã đặt hàng, mở Đơn hàng của tôi rồi chọn đơn cần xem. Trong chi tiết đơn, bạn có thể xem trạng thái xử lý, các sản phẩm đã mua và tổng tiền.',
     ARRAY['xem trạng thái đơn', 'theo dõi đơn hàng']),
    ('83e83f61-32cb-4fa6-81d8-4c3b3ae10007', 'payments',
     'Tôi thanh toán bằng mã QR như thế nào?',
     'Chọn chuyển khoản ngân hàng khi đặt hàng. Mở ứng dụng ngân hàng để quét mã QR của đơn, kiểm tra tài khoản nhận, số tiền và nội dung chuyển khoản trước khi xác nhận.',
     ARRAY['thanh toán bằng mã qr', 'cách quét mã qr']),
    ('83e83f61-32cb-4fa6-81d8-4c3b3ae10008', 'payments',
     'Tôi đã chuyển khoản nhưng đơn vẫn chờ xác nhận thì sao?',
     'Nếu ngân hàng đã báo giao dịch thành công, bạn đừng chuyển thêm lần nữa. Mở chi tiết đơn và chọn Kiểm tra thanh toán. Nếu trạng thái vẫn chưa cập nhật, hãy gửi mã đơn qua Trung tâm hỗ trợ để shop kiểm tra.',
     ARRAY['đã chuyển khoản nhưng', 'chuyển khoản chưa được xác nhận'])
)
INSERT INTO public.faq_items (id, category, question, answer, keywords, is_active)
SELECT s.id, s.category, s.question, s.answer, s.keywords, true
FROM seed AS s
WHERE NOT EXISTS (
  SELECT 1 FROM public.faq_items AS f
  WHERE lower(trim(f.question)) = lower(trim(s.question))
)
ON CONFLICT (id) DO NOTHING;

-- Đối chiếu các câu mà API Customer có thể trả về sau khi chạy.
SELECT category, question
FROM public.faq_items
WHERE is_active IS TRUE
ORDER BY category, question;
