# LENLAB

Customer và Admin dùng Flutter. Hai ứng dụng kết nối cùng API NestJS để đọc danh mục, xử lý đơn hàng và đồng bộ dữ liệu qua Supabase. Backend quản lý khóa dịch vụ, tải ảnh và đối soát chuyển khoản qua SePay.

## Chạy từ bản clone

Cài Flutter với Dart tương thích `^3.13.4` và Node.js. Môi trường dự án đã dùng Flutter 3.47.5 và Node 24.19.0.

1. Trong `lenlab-backend`, chạy `npm ci`, tạo `.env` từ `.env.example` và điền cấu hình dự án. Dùng `USE_MOCK_DATA=false` cho bản kết nối Supabase. Thiết lập database theo thứ tự migration trong [hướng dẫn Backend](lenlab-backend/README.md).
2. Khởi động API bằng `npm run start:dev`. Các ví dụ bên dưới dùng cổng 3000. Thay cổng nếu backend dùng giá trị khác.
3. Chạy `flutter pub get` trong từng thư mục `packages/lenlab_shared`, `apps/customer` và `apps/admin`.
4. Mở hai terminal riêng từ thư mục gốc.

**Customer Web**

```bash
cd apps/customer
flutter run -d edge --dart-define=LENLAB_API_URL=http://127.0.0.1:3000/api
```

**Admin Web**

```bash
cd apps/admin
flutter run -d edge --dart-define=LENLAB_API=true --dart-define=LENLAB_API_URL=http://127.0.0.1:3000/api
```

Chọn trình duyệt có trong `flutter devices`. Với Android Emulator dùng địa chỉ máy chủ `10.0.2.2`. Với điện thoại thật dùng địa chỉ backend mà điện thoại truy cập được. Đăng nhập Admin bằng tài khoản có vai trò quản trị. Chi tiết nằm trong [Customer README](apps/customer/README.md) và [Admin README](apps/admin/README.md).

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

## Assets và phân phối tài liệu

Runtime assets/font/license đã có trong `packages/lenlab_shared/assets/`. `scripts/verify-assets.mjs` kiểm registry, không tải mạng.

`scripts/download-assets.mjs` là công cụ bảo trì Windows dùng `curl.exe`, cần `.design/assets.json` local với entry `{file, url}`. Manifest chứa URL Figma và không được phân phối mặc định; người clone không cần chạy script tải này. Chưa cần manifest public: registry và assets sẵn có đủ cho runtime/kiểm tra. Không đưa cả `.design/`, backup hoặc browser profile lên để sửa setup.

Đọc [chính sách phân phối](docs/DISTRIBUTION-POLICY.md). PDF/DOCX gốc giữ local; không commit `.env`, signing keys, credential thật. Chủ dự án cần xác nhận visibility và quyền chia sẻ ảnh/Figma trước khi publish repository.
