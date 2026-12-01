# 🧶 LENLAB Mobile Backend (NestJS + TypeScript)

Web ERP riêng nằm tại [lenlab-erp](../lenlab-erp/README.md). Chạy migration [007_erp.sql](database/007_erp.sql) sau 006 để dùng ghi chú CSKH, kho có nhật ký và bảo vệ đánh giá đã mua hàng. ERP dùng cùng tài khoản admin; không đưa mật khẩu người dùng hoặc khóa Supabase vào trình duyệt. Bản build backend chạy bằng `npm run start:prod` sau `npm run build`.

Hệ thống Backend REST API phục vụ cho ứng dụng Mobile Thương mại điện tử sản phẩm len handmade **LENLAB** (FE Flutter).

---

## 🚀 Tính năng & Module đã triển khai

| Module | Route Prefix | Mô tả chi tiết |
|---|---|---|
| **Auth** | `/api/auth` | Đăng ký, Đăng nhập (Email/SĐT + Password), Quên mật khẩu, JWT Tokens |
| **Users** | `/api/users` | Xem và cập nhật hồ sơ cá nhân (họ tên, SĐT, ngày sinh, giới tính, avatar) |
| **Addresses** | `/api/addresses` | Sổ địa chỉ giao hàng, thêm, xóa, đặt làm địa chỉ mặc định |
| **Products** | `/api/products` | Danh mục, tìm kiếm, lọc giá, phân trang, chi tiết sản phẩm |
| **Cart** | `/api/cart` | Thêm vào giỏ, cập nhật số lượng, xóa món, thêm trọn bộ nguyên liệu từ Blog/Chatbot |
| **Orders & Checkout** | `/api/orders` | Đặt hàng COD, chuyển khoản ngân hàng, chọn dòng giỏ, voucher, hủy đơn chờ duyệt và mua lại |
| **Payments** | `/api/payments` | QR ngân hàng/SePay và xác minh trạng thái; route VNPay cũ được giữ cho tương thích, không tạo đơn VNPay mới |
| **Vouchers** | `/api/vouchers` | Danh sách mã giảm giá hoạt động, kiểm tra hợp lệ và tính tiền giảm |
| **Reviews** | `/api/products/:id/reviews` | Xem đánh giá sao & viết nhận xét kèm ảnh cho sản phẩm đã mua |
| **Chatbot AI** | `/api/chatbot` | Hỏi đáp tư vấn với Gemini AI, tính nguyên liệu thông minh (số cuộn len cần dùng) |
| **Custom Orders** | `/api/custom-orders` | Đặt hàng sản phẩm custom theo mẫu riêng, nhận báo giá từ Admin, xác nhận chốt đơn |
| **Blogs** | `/api/blogs` | Bài viết hướng dẫn đan móc kèm bộ nguyên liệu để mua nhanh (Blog CTA) |
| **Admin** | `/api/admin` | Dashboard thống kê, duyệt đơn hàng, đối soát chuyển khoản thực tế, khóa/mở khóa user |

---

## 🛠️ Hướng dẫn Chạy Backend

Sau khi clone repo, mở terminal tại `lenlab-backend`, chạy `npm ci`, tạo `.env` local từ [file mẫu](.env.example) rồi điền cấu hình riêng. Dùng `USE_MOCK_DATA=false` để đọc Supabase thật. Backend và ERP được gom vào cùng repo Flutter; không cần clone thêm một thư mục Flutter bên cạnh backend.

Áp dụng [008_checkout_guards.sql](database/008_checkout_guards.sql) trước khi chạy bản API mới. Migration cập nhật cả hai hàm checkout và chặn chuyển trạng thái giao hàng khi chuyển khoản chưa được xác nhận.

Database mới cần schema nền rồi các migration theo thứ tự 001–008. Database đã có dữ liệu chỉ chạy phần còn thiếu sau khi đối chiếu; không tự chạy lại seed/import catalog khi khởi động. Xem [bản bàn giao](../handover-lenlab/README.md) để biết các giới hạn và phần cần kiểm thử.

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
3. Tải ảnh/file qua `POST /api/media`. Ảnh hồ sơ/review/catalog vào `lenlab-images`; ảnh custom và PDF/video vào `lenlab-private`. Admin liên kết file với sản phẩm bằng chức năng Tài liệu sản phẩm số.
4. Chatbot cần `GEMINI_API_KEY`; chọn model bằng `GEMINI_MODEL`. FAQ có từ khóa được trả bằng dữ liệu FAQ, các câu khác gọi Gemini. API `POST /chatbot/conversation` lưu lịch sử tài khoản; `POST /chatbot/message` vẫn là hỏi đáp khách vãng lai.
5. Khôi phục mật khẩu dùng [Resend Send Email](https://resend.com/docs/api-reference/emails/send-email): cấu hình `RESEND_API_KEY` và địa chỉ người gửi đã xác thực trong `EMAIL_FROM`. Mã dùng một lần hết hạn sau 15 phút; không trả mã trong API hoặc log. Không có cấu hình email thì trả lỗi dịch vụ.

API bổ sung: `/api/content/faq`, `/api/content/banners`, `/api/support`, `/api/library`, `/api/returns`, `/api/auth/reset-password`, `/api/auth/change-password`, `/api/admin/manage/metadata` và các resource quản trị. Các API riêng tư kiểm tra JWT; resource quản trị kiểm tra vai trò admin. File đã mua chỉ được tải sau khi trạng thái thanh toán hiện có xác nhận quyền truy cập. Yêu cầu đổi/trả chỉ quản lý tiếp nhận và tiến độ, không tự thực hiện hoàn tiền.
