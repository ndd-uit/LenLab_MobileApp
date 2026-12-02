# LENLAB Admin - Flutter Web

Admin dùng Flutter Web. Entry point mặc định là `LiveAdminApp`: đăng nhập qua backend, chỉ nhận tài khoản `role=admin`, quản lý dữ liệu Supabase qua API. Phiên admin giữ trong bộ nhớ; tải lại trình duyệt cần đăng nhập lại.

Chức năng vận hành: sản phẩm, danh mục, biến thể, kho, ảnh, voucher, blog/nguyên liệu, banner, FAQ, PDF/video, đánh giá và phản hồi, đơn hàng, yêu cầu đổi/trả, custom/báo giá/tiến độ, khóa khách hàng và chat hỗ trợ. Backend thực thi RBAC và validation. Chạy migration 006 trước khi dùng. Phần thanh toán và hoàn tiền không thay đổi trong lượt này.

Preview P2 cũ được giữ cho widget/golden tests và chỉ chạy thủ công bằng `flutter run -d edge --dart-define=LENLAB_DEMO=true`. Các ghi chú fixture bên dưới áp dụng cho preview này.

## Setup

Pubspec yêu cầu Dart `^3.13.4`; môi trường ghi nhận Flutter 3.47.5/Dart 3.13.4. Từ root:

```powershell
Push-Location packages/lenlab_shared
flutter pub get
Pop-Location
cd apps/admin
flutter pub get
flutter devices
flutter run -d edge
```

Chọn thiết bị Web khác nếu `edge` không có trong `flutter devices`. Chưa có hướng dẫn production deployment ở đây.

Login demo lấy từ `MockAdminAuthSource.demoEmail/demoPassword` trong `lib/features/auth/data/admin_auth_source.dart`; chỉ fixture local, không credential thật. Không nhập secret production vào source. Phiên riêng Customer, chỉ RAM; reload mất phiên. Quên mật khẩu/Ghi nhớ đăng nhập chưa tích hợp.

Kiểm tra từ `apps/admin`:

```powershell
flutter analyze
flutter test
```

Baseline kiểm chứng 07/11/2026: 181 Admin tests PASS, không phải bộ test chạy mới trong lượt dọn tài liệu. Giữ `test/goldens/`, không track `test/failures/`. Kiểm assets từ root: `node scripts/verify-assets.mjs`.

## Dữ liệu

`lenlab_shared` chia sẻ source/model/widgets qua dependency path, không chia sẻ RAM giữa Admin Web và Customer Mobile. Fixtures chưa liên thông catalog/order/voucher. Import cùng package không phải đồng bộ hai tiến trình.

Backend dự kiến NestJS/TypeScript + Supabase PostgreSQL; Gemini qua Backend, không secret trực tiếp trong Flutter. API phải cung cấp authorization, IDs/version, transitions, pricing/stock/payment và idempotency có thẩm quyền. Không coi mock là đã thanh toán/thu tiền COD. COD voucher mới Customer vẫn bị khóa.

Xem [root README](../../README.md), [cleanup](../../docs/FE-SCOPE-CLEANUP.md), [audit](../../docs/REMAINING-MVP-WORKFLOWS-AUDIT.md), [roadmap](../../docs/REMAINING-MVP-IMPLEMENTATION-ROADMAP.md). Báo cáo cũ chỉ là lịch sử khi mâu thuẫn scope mới.

FE-03: Product CRUD/hiển thị và chọn hai danh mục hiện có, Order transitions demo và Voucher draft/publish trong RAM đã được bổ sung. Chuyển trang giữ state; logout/đăng nhập mới xóa thay đổi riêng. Không đồng bộ Customer, không thu tiền/trừ stock/consume quota. Xem [FE-03](../../docs/FE-03.md).

Rà lại UI 08/11/2026: sản phẩm có Thêm mới/Sửa/Thao tác từng dòng; đơn hàng đổi trạng thái trong Chi tiết, voucher có lưu/publish trong RAM. Khách hàng, hội thoại, kịch bản chatbot, đánh giá và cấu hình vẫn chỉ xem. Các nút chưa có command được khóa màu xám và có giải thích; không coi đổi kiểu hiển thị là đã triển khai các chức năng này. Chưa hỗ trợ tạo đơn trực tiếp từ Admin, thao tác hàng loạt, thông báo hoặc đổi theme. Thông báo cấu hình hiển thị trạng thái mẫu bằng chữ, không là công tắc dịch vụ thật.
