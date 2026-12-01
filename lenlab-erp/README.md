# LENLAB ERP

Web quản trị riêng cho LENLAB, dùng tài khoản `role=admin` từ backend NestJS hiện có. Customer Flutter và ERP cùng đọc/ghi Supabase thông qua backend; không đưa khóa Supabase service-role vào trình duyệt.

## Chạy local

1. Chạy migration [007_erp.sql](../lenlab-backend/database/007_erp.sql) bằng Supabase SQL Editor, sau các migration 001–006.
2. Trong thư mục backend: `npm run start:dev`.
3. Trong thư mục này: `npm start`, mở <http://localhost:4173>.
4. Đăng nhập bằng email/mật khẩu quản trị đã tạo. Không lưu mật khẩu trong mã nguồn.

Web không cần cài thêm thư viện. Node server phục vụ file tĩnh và chuyển tiếp `/api` sang `http://127.0.0.1:3000`. Có thể đổi `PORT` và `LENLAB_API_ORIGIN`. Chỉ bind loopback cho phát triển; chưa cấu hình hosting production. Token admin nằm trong sessionStorage của tab, xóa khi đăng xuất; backend luôn kiểm tra tài khoản/vai trò/trạng thái.

## Chức năng

- Dashboard theo khoảng ngày, biểu đồ doanh thu, trạng thái đơn, hàng sắp hết, xuất CSV.
- Đơn hàng: xem sản phẩm/giá/giảm giá/địa chỉ, xác nhận → chuẩn bị → đang giao → đã giao. Chuyển trạng thái có kiểm tra trạng thái cũ và nhật ký.
- Sản phẩm, danh mục, biến thể, giá, ảnh chính/phụ, PDF/video riêng tư; ẩn sản phẩm thay vì xóa lịch sử.
- Kho: tồn khả dụng theo SKU, cảnh báo dưới 5, nhập/xuất/kiểm kê bằng số lượng tăng/giảm và lý do; khóa dòng và kiểm tra tồn trước khi ghi. Tự ghi biến động từ checkout/hoàn tồn kể từ migration 007. Thao tác qua kho ERP ghi người thực hiện; thay đổi từ các luồng cũ ghi là hệ thống.
- Khách hàng: thông tin hồ sơ, địa chỉ, lịch sử mua hàng, khóa/mở khóa; API chỉ chọn các trường cho phép, không trả mật khẩu/hash/google identity/token.
- Đánh giá: xác minh qua đơn đã giao chứa đúng sản phẩm và đúng khách. Backend chỉ cho shop phản hồi. Trigger database giữ nguyên nội dung/sao/ảnh/độ hiển thị và không cho xóa đánh giá đã xác minh.
- CSKH: ghi chú nội bộ, cờ cần hỗ trợ, danh sách chờ xử lý, đánh dấu hoàn tất; không đưa ghi chú vào API customer.
- Storage: duyệt thư mục ảnh công khai/tệp riêng tư, tải ảnh/PDF/video lên, xem trước ảnh/video và liên kết tệp vào sản phẩm/nội dung. Link riêng tư hết hạn sau 5 phút. Không xóa tệp đang dùng trực tiếp từ thư viện.
- Bài viết, nguyên liệu liên quan, banner, FAQ, voucher; đơn custom/báo giá/tiến độ. Nhật ký ghi chú/kho/trạng thái đơn thực hiện từ ERP.

## Cách tính và giới hạn

Doanh thu báo cáo theo nhóm đơn được **tạo trong khoảng ngày** (múi giờ Việt Nam), loại đơn hủy; ghi nhận đơn có trạng thái thanh toán đã xác nhận hoặc COD đã giao. Đây không phải báo cáo quyết toán ngân hàng, công nợ hay lợi nhuận. Chưa có giá vốn, nhà cung cấp, nhiều kho, kế toán, thuế, hoàn tiền hay tích hợp vận chuyển. Không sửa luồng SePay/thanh toán của ứng dụng.

Một số danh sách dùng phân trang 50 bản ghi; tìm kiếm sản phẩm/nội dung/đánh giá áp dụng trên trang hiện tại và được ghi rõ ở ô tìm kiếm. Tìm khách hàng/mã đơn/SKU qua backend. Cấu hình quên mật khẩu/chat, chính sách đổi trả và nghiệp vụ hoàn trả để sau theo phạm vi đã chốt.

## Kiểm tra

`npm run check` kiểm tra cú pháp. `npm test` kiểm tra escaping, URL media, CSV và tìm kiếm. Kiểm tra nghiệp vụ/quyền API tại bộ test backend. Các chức năng cần migration 007 phải được kiểm thử trực tiếp sau khi chạy SQL.
