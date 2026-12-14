# 🧶 LENLAB Mobile Backend (NestJS + TypeScript)

Cấu hình `JWT_SECRET` bằng khóa ngẫu nhiên riêng cho từng môi trường. Backend sẽ dừng khi thiếu khóa hoặc dùng giá trị mẫu. Giữ nguyên khóa đang dùng khi triển khai để các phiên đăng nhập hiện tại tiếp tục hoạt động.

Bản build backend chạy bằng `npm run start:prod` sau `npm run build`. Migration [007_erp.sql](database/007_erp.sql) bổ sung ghi chú CSKH, nhật ký kho và bảo vệ đánh giá đã mua hàng.

Phân trang Admin dùng **10 bản ghi/trang**. Sau các migration 001–019, áp dụng [admin_page_size_10](database/20261210030921_admin_page_size_10.sql) để đồng bộ các RPC danh sách đơn hàng, khách hàng và hội thoại với cấu hình `apps/admin/lib/shared/admin_pagination.dart`.

Kéo thả banner dùng migration [banner_drag_order](database/20261210093518_banner_drag_order.sql) và `PATCH /api/admin/manage/banners/reorder`. Thứ tự được lưu trong một giao dịch; nếu danh sách hoặc thứ tự đã thay đổi, API trả 409 để Admin tải lại.

Voucher mới và voucher cũ chưa đặt giới hạn dùng migration [voucher_default_customer_limit](database/20261211004500_voucher_default_customer_limit.sql): mỗi khách dùng tối đa một lần. Migration đặt mặc định `1`, bổ sung `NOT NULL` và tăng phiên bản các voucher được sửa để Admin tải lại trước khi cập nhật.

Hệ thống Backend REST API phục vụ cho ứng dụng Mobile Thương mại điện tử sản phẩm len handmade **LENLAB** (FE Flutter).

---

## 🚀 Tính năng & Module đã triển khai

| Module | Route Prefix | Mô tả chi tiết |
|---|---|---|
| **Auth** | `/api/auth` | Đăng ký, Đăng nhập (Email/SĐT + Password), Quên mật khẩu, JWT Tokens |
| **Users** | `/api/users` | Xem và cập nhật hồ sơ cá nhân (họ tên, SĐT, ngày sinh, giới tính, avatar) |
| **Addresses** | `/api/addresses` | Sổ địa chỉ giao hàng, thêm, xóa, đặt làm địa chỉ mặc định |
| **Products** | `/api/products` | Danh mục, tìm kiếm, lọc giá, phân trang, chi tiết sản phẩm |
| **Cart** | `/api/cart` | Thêm vào giỏ, cập nhật số lượng, xóa món và thêm trọn bộ nguyên liệu |
| **Orders & Checkout** | `/api/orders` | Đặt hàng COD hoặc chuyển khoản, chọn dòng giỏ, voucher, lịch sử đơn và mua lại |
| **Payments** | `/api/payments` | QR ngân hàng/SePay và xác minh trạng thái; route VNPay cũ được giữ cho tương thích, không tạo đơn VNPay mới |
| **Vouchers** | `/api/vouchers` | Danh sách mã giảm giá hoạt động, kiểm tra hợp lệ và tính tiền giảm |
| **Reviews** | `/api/products/:id/reviews` | Xem đánh giá sao & viết nhận xét kèm ảnh cho sản phẩm đã mua |
| **Chatbot AI** | `/api/chatbot` | Hỏi đáp tư vấn với Gemini AI, tính nguyên liệu thông minh (số cuộn len cần dùng) |
| **Custom Orders** | `/api/custom-orders` | Đặt hàng sản phẩm custom theo mẫu riêng, nhận báo giá từ Admin, xác nhận chốt đơn |
| **Admin** | `/api/admin` | Dashboard thống kê, duyệt đơn hàng, đối soát chuyển khoản thực tế, khóa/mở khóa user |

---

## 🛠️ Hướng dẫn Chạy Backend

Sau khi clone repo, mở terminal tại `lenlab-backend`, chạy `npm ci`, tạo `.env` local từ [file mẫu](.env.example) rồi điền cấu hình riêng. Dùng `USE_MOCK_DATA=false` để đọc Supabase thật.

Áp dụng [008_checkout_guards.sql](database/008_checkout_guards.sql) trước khi chạy bản API mới. Migration cập nhật cả hai hàm checkout và chặn chuyển trạng thái giao hàng khi chuyển khoản chưa được xác nhận.

Database mới cần schema nền rồi các migration theo thứ tự 001–014. Với database đã có dữ liệu, đối chiếu và áp dụng các migration còn thiếu. [Migration 009](database/009_physical_checkout_scope.sql) ngăn tạo mới dòng đơn sản phẩm số và giữ nguyên dữ liệu cũ. [Migration 010](database/010_variant_delete_guards.sql) bảo vệ các liên kết giỏ và đơn hàng khi xóa biến thể. Bản Admin dùng phân trang từ backend cần [migration 013](database/013_admin_list_pagination.sql) cho danh sách đơn hàng, khách hàng và hội thoại. [Migration 014](database/014_readable_order_codes_and_skus.sql) thêm mã đơn hiển thị `LEN-000001` và tự cấp SKU theo tên sản phẩm khi để trống. Tra cứu và đối soát SePay vẫn dùng mã nội bộ hiện có.

### 1. Khởi động ở chế độ Development (Hot Reload)
Mở PowerShell hoặc Terminal tại thư mục `lenlab-backend`:
```powershell
npm run start:dev
```

### 2. Xem tài liệu API trực quan (Swagger UI)
Truy cập trình duyệt:
👉 **http://localhost:3000/api/docs**

---

## ⚙️ Cấu hình biến môi trường (`.env`)

Nhận key riêng từ chủ dự án và điền vào `.env`; [`.env.example`](.env.example) là danh sách cấu hình chuẩn để tham khảo. Không dùng chung JWT secret mẫu. Google sign-in cần Web OAuth client ID, QR/SePay cần cấu hình do người phụ trách thanh toán cung cấp. AI và email là dịch vụ tùy chọn; chưa cấu hình thì chức năng tương ứng sẽ báo chưa sẵn sàng.

> [!NOTE]
Chế độ demo chỉ phục vụ test khi bật rõ `USE_MOCK_DATA=true`. Khi dùng Supabase, đặt `USE_MOCK_DATA=false`; lỗi dữ liệu hoặc Gemini được báo rõ, không trả sản phẩm/bài viết/câu trả lời AI giả.

## Hoàn thiện chức năng customer và admin

1. Sau các migration 001–005, chạy [006_feature_completion.sql](database/006_feature_completion.sql) trong SQL Editor. Script bổ sung các hàm lưu địa chỉ nguyên tử, bảng khôi phục mật khẩu/link tải/đổi trả/banner và hai bucket Storage; không đổi hàm checkout hay thanh toán.
2. Khởi động lại backend. Customer dùng entrypoint hiện có. Admin Flutter Web mặc định dùng API thật, chỉ nhận user có `role=admin`; không tạo tài khoản quản trị công khai qua register.
   Nếu chưa có admin, chạy `npm run admin:create` trong terminal backend. Script hỏi email mới, tên và mật khẩu ẩn; không ghi đè/nâng quyền tài khoản đang có. Không commit thông tin đăng nhập.
3. Tải ảnh qua `POST /api/media`. Ảnh hồ sơ, đánh giá và danh mục vào `lenlab-images`. Ảnh đơn theo mẫu vào `lenlab-private`.
4. Chatbot cần `GEMINI_API_KEY`; chọn model bằng `GEMINI_MODEL`. FAQ có từ khóa được trả bằng dữ liệu FAQ, các câu khác gọi Gemini với sản phẩm đang bán và lịch sử riêng của tài khoản. Card sản phẩm được kiểm tra lại giá/tồn trên backend. Chạy migration `supabase/migrations/20261211032555_chatbot_product_cards.sql` trước khi dùng bản mới. API `POST /chatbot/conversation` lưu lịch sử tài khoản; `POST /chatbot/message` vẫn là hỏi đáp khách vãng lai. Xem [hướng dẫn chatbot](CHATBOT.md).
5. Khôi phục mật khẩu dùng [Resend Send Email](https://resend.com/docs/api-reference/emails/send-email): cấu hình `RESEND_API_KEY` và địa chỉ người gửi đã xác thực trong `EMAIL_FROM`. Mã dùng một lần hết hạn sau 15 phút; không trả mã trong API hoặc log. Không có cấu hình email thì trả lỗi dịch vụ.

Các API hỗ trợ hiện có gồm `/api/content/faq`, `/api/support`, `/api/auth/reset-password`, `/api/auth/change-password` và `/api/admin/manage/metadata`. Các API riêng tư kiểm tra JWT và các resource quản trị kiểm tra vai trò admin.
