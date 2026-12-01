# LENLAB - Flutter, Backend và ERP

Branch này chứa toàn bộ source Flutter, backend NestJS, web ERP và tài liệu bàn giao. Sau khi clone, các thư mục `lenlab-backend/`, `lenlab-erp/`, `apps/` và `packages/` cùng nằm trong root repo; không cần tạo thêm thư mục `LenLab_MobileApp` lồng bên trong.

## Backend, ERP và tài liệu bàn giao

Backend: [hướng dẫn](lenlab-backend/README.md), [cấu hình mẫu](lenlab-backend/.env.example), [SQL](lenlab-backend/database/). Tạo `.env` local từ file mẫu và nhận key riêng từ chủ dự án. Với Supabase đã có dữ liệu, chỉ chạy migration còn thiếu theo thứ tự 001–007; không chạy lại schema/seed hoặc script nhập catalog tự động.

```powershell
# Từ root repo
cd lenlab-backend
npm ci
Copy-Item .env.example .env
# Điền .env bằng cấu hình của môi trường cần dùng.
npm run build
npm run start:prod

# Terminal riêng, từ root repo
cd lenlab-erp
npm start
```

Swagger: <http://localhost:3000/api/docs>. ERP: <http://localhost:4173>, dùng tài khoản `role=admin`; xem [ERP README](lenlab-erp/README.md). Tạo admin mới bằng `npm run admin:create` tại backend sau khi cấu hình database.

[Tài liệu bàn giao và hướng dẫn đọc](handover-lenlab/README.md) có bản Word, danh mục 90 API và metadata quản trị. Không commit `.env`, khóa dịch vụ, dữ liệu xuất từ database, `node_modules` hoặc output build. Luồng thanh toán được giữ nguyên; file mẫu chỉ liệt kê tên cấu hình cần nhận riêng.

Customer là Flutter Mobile; Admin là Flutter Web. Hai entrypoint mặc định gọi REST API NestJS và dùng Supabase thông qua backend. Fixtures mock được giữ riêng cho bộ test và chế độ xem thiết kế của Admin (`--dart-define=LENLAB_DEMO=true`).

`lenlab_shared` dùng chung source/model/widgets, **không phải bộ nhớ dùng chung** giữa hai ứng dụng. Backend là NestJS/TypeScript, database Supabase PostgreSQL. Gemini, email và Storage được gọi qua backend; không đặt service role hoặc secret trong Flutter.

Trước khi dùng các chức năng mới, chạy [migration 006](lenlab-backend/database/006_feature_completion.sql) trong Supabase SQL Editor, sau các migration 001–005. Migration thêm sổ địa chỉ giao dịch, Storage, thư viện file, đổi/trả và hỗ trợ quản trị; không sửa luồng thanh toán. ERP cần thêm [migration 007](lenlab-backend/database/007_erp.sql).

## Môi trường

- Các pubspec khai báo Dart `^3.13.4`; dùng Flutter SDK có Dart tương thích. Môi trường ghi nhận Flutter 3.47.5/Dart 3.13.4, chưa pin SDK trong repo.
- Customer: Android SDK và thiết bị/emulator; iOS cần macOS + Xcode. Customer chưa cấu hình Web.
- Admin: thiết bị Web có trong `flutter devices`.
- Node chỉ cần cho scripts bảo trì/kiểm tra, không cần chạy Flutter. Đã kiểm assets với Node v24.19.0. Scripts dùng `import.meta.dirname`; browser audit còn dùng WebSocket global. Chưa xác minh Node tối thiểu.

## Setup từ clean clone

Tại root, sau khi cài Flutter và cấu hình platform:

```powershell
flutter --version
flutter doctor
flutter devices
foreach ($project in @('packages/lenlab_shared', 'apps/customer', 'apps/admin')) {
  Push-Location $project
  try {
    flutter pub get
    if ($LASTEXITCODE -ne 0) { throw "Dependency setup failed: $project" }
  } finally { Pop-Location }
}
```

Giữ hai app `pubspec.lock`; shared dependency dùng path tương đối trong repo. Mock không cần Backend, `.env`, secret, manifest Figma local hoặc tải lại assets. Snapshot chỉ từ file dự kiến public đã được kiểm dependency offline, analyzer/tests và Android debug APK với SDK/package/Gradle cache của máy. Chưa kiểm clone GitHub thật trên máy mới hoặc chạy APK trên thiết bị; không phải chứng nhận build release.

Customer:

```powershell
cd apps/customer
flutter run -d <device-id>
```

Admin trong terminal khác:

```powershell
cd apps/admin
flutter run -d edge
```

Dùng `edge` khi có trong `flutter devices`. Admin đăng nhập bằng tài khoản thật có `role=admin` trong bảng `users`. Customer đăng ký qua API hoặc đăng nhập Google. Customer mặc định gọi `http://10.0.2.2:3000/api` (Android emulator); Admin mặc định gọi `http://localhost:3000/api`. Có thể đổi bằng `--dart-define=LENLAB_API_URL=http://<host>:3000/api`. Giữ các `dart-define` Google đang sử dụng khi chạy lại app. Xem [Admin README](apps/admin/README.md).

## Kiểm tra

Từ root, PowerShell:

```powershell
foreach ($project in @('packages/lenlab_shared', 'apps/customer', 'apps/admin')) {
  Push-Location $project
  try {
    flutter analyze
    if ($LASTEXITCODE -ne 0) { throw "Analyze failed: $project" }
    flutter test
    if ($LASTEXITCODE -ne 0) { throw "Tests failed: $project" }
  } finally { Pop-Location }
}
node scripts/verify-assets.mjs
```

Kiểm chứng snapshot ngày 07/11/2026: **789 tests chạy mới PASS** (Shared 149 / Customer 459 / Admin 181), analyzer sạch; 518 assets hợp lệ; Android debug APK build thành công. Snapshot không chứa cache/build cũ của dự án; dependency resolve offline vẫn dùng package cache của máy. Chưa release signing/native smoke. Giữ `apps/*/test/goldens/`; `test/failures/` chỉ là diagnostic local.

## Cấu trúc

```text
apps/customer/             Flutter Mobile, routes/features và tests
apps/admin/                Flutter Web quản trị qua API; preview P2 riêng cho test/demo
packages/lenlab_shared/    Models, Store/Source, widgets và runtime assets/fonts
lenlab-backend/            NestJS API, SQL migrations, scripts và tests
lenlab-erp/                Web quản trị riêng, dùng API cùng backend
handover-lenlab/           Word bàn giao, API inventory và admin metadata
scripts/                   Kiểm assets và công cụ bảo trì
docs/                      Markdown whitelist; bản gốc giữ local
```

## Trạng thái và giới hạn

- Customer có catalog/detail/biến thể/ảnh, lọc khoảng giá, hồ sơ/avatar, sổ địa chỉ, giỏ selected lines, lịch sử/chi tiết/hủy đơn, đánh giá sau mua, yêu cầu đổi/trả, chatbot và ước tính nguyên liệu, custom kèm ảnh/báo giá, blog mua nhanh và thư viện PDF/video. Backend kiểm tra quyền sở hữu và phân quyền độc lập với UI.
- Guest xem sản phẩm/sửa giỏ; bắt buộc Auth trước đặt đơn. Không tự merge Guest/account; P0-04 dừng 4A. Không tự chọn hàng khi selection rỗng.
- Luồng voucher/checkout/thanh toán hiện có do phần tích hợp riêng phụ trách; lượt hoàn thiện chức năng không sửa mã thanh toán.
- Admin mặc định dùng tài khoản có quyền admin để CRUD sản phẩm/danh mục/biến thể/kho/ảnh/voucher/bài viết/banner/FAQ/tài liệu; xử lý đơn, đổi/trả, báo giá và tiến độ custom; xem lịch sử khách hàng và nhắn hỗ trợ. Thống kê lấy từ database.
- Gemini cần `GEMINI_API_KEY` và `GEMINI_MODEL` ở backend. Khôi phục mật khẩu cần `RESEND_API_KEY` và `EMAIL_FROM`. Chưa cấu hình dịch vụ thì app báo lỗi rõ, không giả thông báo thành công. Chat nhân viên cập nhật bằng polling 5–6 giây khi mở màn hình.
- Tài liệu đã mua được cấp quyền theo trạng thái thanh toán do backend hiện có xác nhận; link tải dùng một lần và hết hạn sau 2 phút. File/ảnh mẫu riêng tư nằm trong bucket private. Android release vẫn cần signing và kiểm thử thiết bị trước khi phát hành.

Tham khảo [scope lịch sử](docs/WORKFLOW-SCOPE.md), [cleanup](docs/FE-SCOPE-CLEANUP.md), [audit cũ](docs/REMAINING-MVP-WORKFLOWS-AUDIT.md), [roadmap cũ](docs/REMAINING-MVP-IMPLEMENTATION-ROADMAP.md), [R2](docs/P1-01-R2.md). Các ghi chú mock/chưa nối API trong hồ sơ cũ mô tả baseline trước lượt hoàn thiện chức năng theo yêu cầu mới.

## Assets và phân phối tài liệu

Runtime assets/font/license đã có trong `packages/lenlab_shared/assets/`. `scripts/verify-assets.mjs` kiểm registry, không tải mạng.

`scripts/download-assets.mjs` là công cụ bảo trì Windows dùng `curl.exe`, cần `.design/assets.json` local với entry `{file, url}`. Manifest chứa URL Figma và không được phân phối mặc định; người clone không cần chạy script tải này. Chưa cần manifest public: registry và assets sẵn có đủ cho runtime/kiểm tra. Không đưa cả `.design/`, backup hoặc browser profile lên để sửa setup.

Đọc [chính sách phân phối](docs/DISTRIBUTION-POLICY.md). PDF/DOCX gốc giữ local; không commit `.env`, signing keys, credential thật. Chủ dự án cần xác nhận visibility và quyền chia sẻ ảnh/Figma trước khi publish repository.
