# LENLAB Admin - Flutter Web

Admin dùng Flutter Web và giữ giao diện `AdminApp`. Chế độ mặc định vẫn dùng dữ liệu demo. Để kiểm tra đăng nhập, sản phẩm và xử lý đơn qua backend, chạy từ `apps/admin`:

```powershell
flutter run -d edge --dart-define=LENLAB_API=true --dart-define=LENLAB_API_URL=http://127.0.0.1:3000/api
```

Chế độ thử nghiệm chỉ chấp nhận tài khoản `role=admin`. Danh sách và chi tiết đơn đọc API. Đơn COD có thể được duyệt, bắt đầu giao và xác nhận đã giao. Backend kiểm tra điều kiện thanh toán và trạng thái tại mỗi lần cập nhật.

Màn Sản phẩm đọc sản phẩm và danh mục từ API và hỗ trợ thêm, sửa, ẩn sản phẩm. Tồn kho của sản phẩm có nhiều biến thể được hiển thị ở dạng tổng, với việc chỉnh kho theo từng biến thể dành cho màn quản lý biến thể. Ảnh chính nhận liên kết HTTPS hoặc chọn tệp. Trong mục **Banner**, Admin thêm, sửa, sắp thứ tự hoặc ẩn banner Trang chủ. Customer đọc các banner đang bật.

Trong **Sản phẩm**, mở **Quản lý danh mục** để tạo hoặc đổi tên danh mục. Chọn **Thao tác → Biến thể và tồn kho** ở từng sản phẩm để thêm biến thể hoặc sửa giá, tồn, màu và kích thước. Tên và SKU của biến thể đã tạo được giữ ổn định. Nếu số tồn đã đổi sau khi mở form, đóng form để tải lại trước khi lưu. Giá bán cơ bản nằm ở form sản phẩm, còn giá của biến thể được dùng khi khách chọn biến thể đó.

Mục **Mã giảm giá** kết nối voucher cố định và phần trăm. Nhập mã, mức giảm, giá trị đơn tối thiểu, số lượt và ngày bắt đầu/hết hạn theo giờ Việt Nam. Lưu nháp giữ voucher ngoài danh sách công khai. Bấm **Publish** để khách có thể dùng mã, hoặc **Unpublish** để ẩn mã khỏi Customer. Nếu voucher đã đổi ở một phiên khác, tải lại danh sách trước khi sửa.

Trong chế độ API, mở **Hội thoại → Tin nhắn khách hàng** để xem các tài khoản đã gửi tin và trả lời trong hội thoại tương ứng. Khi mở màn này, danh sách và cuộc trò chuyện đang xem tự kiểm tra tin mới khoảng 6 giây một lần. Customer cũng thấy phản hồi khi tải lại hoặc sau lần kiểm tra tự động. Hội thoại gắn với tài khoản Customer. Admin có thể xem số tin chưa đọc và đánh dấu hội thoại đã xử lý.

**Khách hàng** hiển thị tài khoản, số đơn và lịch sử đơn từ backend. Trong chi tiết của Customer, dùng công tắc khóa để xác nhận khóa hoặc mở lại tài khoản. **Đánh giá** hiển thị nội dung khách gửi, hỗ trợ lọc và cho phép Admin viết hoặc sửa phản hồi của shop. Customer thấy nội dung phản hồi cùng đánh giá đang hiển thị. **Tổng quan** lấy doanh thu, đơn đang hoạt động, số khách và số biến thể tồn dưới 5 từ API, cùng sản phẩm đang bán. Có thể lọc biểu đồ doanh thu theo kỳ.

Chọn tệp cần dịch vụ Storage và bucket `lenlab-images` từ migration 006. Backend chấp nhận URL HTTP của bucket này khi URL thuộc chính Supabase loopback đang cấu hình để chạy local.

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

FE-03: Product CRUD/hiển thị và chọn hai danh mục hiện có, Order transitions demo và Voucher draft/publish trong RAM đã được bổ sung. Chuyển trang giữ state; logout/đăng nhập mới xóa thay đổi riêng. Không đồng bộ Customer, không thu tiền/trừ stock/consume quota. Xem FE-03 (báo cáo nội bộ).

Rà lại UI 08/11/2026: sản phẩm có Thêm mới/Sửa/Thao tác từng dòng; đơn hàng đổi trạng thái trong Chi tiết, voucher có lưu/publish trong RAM. Khách hàng, hội thoại, kịch bản chatbot, đánh giá và cấu hình vẫn chỉ xem. Các nút chưa có command được khóa màu xám và có giải thích; không coi đổi kiểu hiển thị là đã triển khai các chức năng này. Chưa hỗ trợ tạo đơn trực tiếp từ Admin, thao tác hàng loạt, thông báo hoặc đổi theme. Thông báo cấu hình hiển thị trạng thái mẫu bằng chữ, không là công tắc dịch vụ thật.
