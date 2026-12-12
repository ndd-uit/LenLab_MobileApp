# LENLAB Customer

## Android APK cài thử (API thật)

Chạy từ `apps/customer` trong Git Bash:

```bash
flutter build apk --release --dart-define-from-file=config/android-test.json
```

APK: `build/app/outputs/flutter-apk/app-release.apk`. Cấu hình công khai trong `config/android-test.json` trỏ tới API Render và Google Web Client ID; không chứa khóa backend. Entrypoint là `lib/main.dart`, không phải bản voucher demo.

Bản cài thử có tên LENLAB, icon thương hiệu, package `vn.lenlab.lenlab_customer`, version `1.0.0+4`, quyền Internet trong manifest chính. Release hiện dùng chứng chỉ debug của máy build, chỉ để cài thử; chưa cấu hình khóa phát hành lên store.

Web Client ID đã đối chiếu trong Google Cloud: `483353839487-qlunc29uah801labr0kf2l9f34qjsh9s.apps.googleusercontent.com`. ID bắt đầu `483353839487-u3tnh750` thuộc loại Android, trước đây bị dùng nhầm làm Web Client ID và gây lỗi native `[28444] Developer console is not set up correctly`. `config/android-test.json` và giá trị mặc định trong `api_customer_auth_source.dart` đã sửa. Render phải đặt `GOOGLE_WEB_CLIENT_ID` đúng giá trị Web phía trên rồi redeploy. Không đưa Client Secret vào APK.

Google Android OAuth phải đăng ký package trên cùng project với Web Client ID và đúng SHA-1 chứng chỉ APK. APK hiện tại đã kiểm tra SHA-1 `BF:C1:62:22:E8:B0:90:1A:58:2E:6C:9A:35:83:0F:74:E4:C2:08:00`. Chủ dự án xác nhận Android client và danh sách Test users đã cấu hình. Đăng ký mới, đăng xuất và đăng nhập lại bằng email/mật khẩu đã thử thành công trên APK ở Pixel 4 với backend Render. Sau khi sửa Web Client ID và chủ dự án cập nhật Render, đăng nhập Google trên Pixel 4 đã thành công và tải được hồ sơ từ backend. Chưa kiểm thử lại Google trên điện thoại thật. Khi đổi máy/khóa ký, kiểm tra SHA-1 lại bằng `android/gradlew signingReport`.

Sau khi cài cần thử trên điện thoại thật: mở sản phẩm/ảnh, đăng nhập và mở lại app, chọn/upload avatar và ảnh đánh giá, COD, lưu QR qua hộp chọn tệp Android, mở app ngân hàng rồi quay lại LENLAB, chatbot và card sản phẩm. Không dùng nút mở ngân hàng hoặc tải QR để xác nhận thanh toán; trạng thái lấy từ backend.

## Đợt sửa lỗi nhóm test 12/12/2026

- Checkout API gộp thành Tổng quan đơn hàng, chọn địa chỉ từ sổ địa chỉ và phương thức COD/chuyển khoản ngay trên màn hình. Mỗi lượt checkout tải lại địa chỉ mặc định; ghi chú chỉ xóa sau khi backend tạo đơn thành công.
- Ví voucher chỉ hiện một nhãn HSD; giỏ và ví hiển thị số tiền sau giảm. Admin nhập giá gốc và giá khuyến mãi; Customer hiển thị giá gốc gạch ngang theo đúng phân loại.
- Có lưu ảnh QR trên Android và mở một số app ngân hàng hỗ trợ VietQR. Web mở ảnh QR ở thẻ mới để lưu bằng trình duyệt vì VietQR không cho phép fetch chéo origin. Badge Trung tâm hỗ trợ đếm phản hồi nhân viên chưa đọc, giới hạn hiển thị `99+`; avatar đồng bộ về menu sau khi tải/lưu hồ sơ.
- Banner có dấu chấm chỉ vị trí; ảnh thiết kế do chủ dự án thay qua Admin.
- Hai migration `20261212033307_customer_support_notifications.sql` và `20261212033402_variant_promotion_prices.sql` đã áp dụng lên Supabase dự án LENLAB. Cần triển khai backend mới để có API thông báo hỗ trợ và ghi giá khuyến mãi.

License mà `flutter doctor` còn báo thiếu là microXR emulator, không dùng cho APK điện thoại này; không cần nhận license đó để chạy bản cài thử.

## Phân phối bản test bằng Firebase và GitHub

Workflow [Customer APK - Firebase testers](../../.github/workflows/customer-firebase.yml) chạy khi push lên `main` có thay đổi Customer, Shared hoặc workflow. Có thể chạy lại trong GitHub → Actions → Run workflow. Workflow dùng Flutter 3.47.5 trên Windows để so đúng bộ ảnh golden đã duyệt, chạy analyzer/tests trước khi build APK release, rồi phân phối tới nhóm `lenlab-testers` trong Firebase project `lenlab-chatbot`.

Firebase Android App ID: `1:483353839487:android:e3df8db15a42008888bc4a`, package `vn.lenlab.lenlab_customer`. Không cần thêm Firebase SDK hoặc thay cơ chế đăng nhập/backend để phân phối APK. Tester mở [App Distribution](https://appdistribution.firebase.google.com/), đăng nhập bằng email được mời và cài App Tester trên Android. Bản mới được thông báo; tester vẫn bấm cập nhật/cài đặt.

Chứng chỉ ký được giữ từ APK cài thử hiện tại. Secret repository `ANDROID_TEST_KEYSTORE_B64` chứa keystore ở dạng base64 và được GitHub mã hóa, chỉ được khôi phục tạm trên runner và xóa cuối job. Trước khi build, script kiểm tra SHA-256 chứng chỉ; thiếu/sai khóa sẽ dừng thay vì tạo APK không cập nhật được. Đây là khóa debug dành cho nhóm test; khi phát hành store cần kế hoạch khóa ký riêng.

Xác thực Firebase dùng Workload Identity Federation qua service account `lenlab-app-distribution@lenlab-chatbot.iam.gserviceaccount.com`, chỉ có quyền Firebase App Distribution. Provider giới hạn repository ID, owner ID, nhánh `main` và đúng đường dẫn workflow. Không có JSON private key Google hoặc token cá nhân trong repository.

Version code CI là `1000 + github.run_number`, lớn hơn bản test 4 và tăng theo mỗi lượt chạy. Nếu build local để cài đè bản CI, phải truyền `--build-number` lớn hơn bản đã cài. APK cũng được giữ trong GitHub Actions Artifacts 14 ngày. Dữ liệu nhóm tester được quản lý trong Firebase, không lưu email trong mã nguồn.

## Ghi chú phát triển và lịch sử

Flutter/Dart cho Customer. Điểm khởi chạy `lib/main.dart` dùng backend. Truyền `--dart-define=LENLAB_API_URL=http://127.0.0.1:3000/api` khi chạy Web local và chỉnh URL theo địa chỉ backend trên thiết bị. Các ghi chú fixture bên dưới áp dụng cho `lib/main_voucher_demo.dart` hoặc các test dùng Store mock.

Trong chế độ API, đơn chuyển khoản đang chờ thanh toán có thể mở lại mã QR tại **Đơn hàng → Chi tiết → Mở mã QR**. **Kiểm tra thanh toán** tải lại chi tiết từ backend. Nếu backend đã xác nhận tiền, chi tiết hiển thị trạng thái mới và ẩn nút mở QR. Đóng hộp QR cũng tải lại chi tiết; thao tác này không xác nhận đã chuyển tiền.

P0-04 dừng ở đợt 4A: giỏ/checkbox/coupon Guest/A/B tách riêng trong RAM. Guest và B mới rỗng, hàng fixture thuộc A; coupon không tự áp. Logout giữ giỏ account và tạo Guest mới rỗng. Quyết định hiện hành: không tự động merge giỏ Guest/account, không triển khai 4B/4C. Dữ liệu Guest pending của implementation cũ vẫn chỉ được giữ riêng, không phải cam kết sẽ merge. Giỏ của detached COD chưa reconcile; không tuyên bố 4C hoàn tất. Xem [báo cáo 4A](../../docs/P0-04-BATCH-4A.md).

Mốc lịch sử đợt 3: profile/avatar, địa chỉ, đơn hàng, favorites và Custom đã tách theo user ID trong RAM. Draft và form riêng được vô hiệu hóa khi đổi phiên; COD hoàn tất ở phiên cũ trở lại lịch sử đúng chủ đơn một lần. Giỏ đã được tách tiếp ở 4A như trên; xử lý giỏ detached COD vẫn chưa hoàn thành. Xem [báo cáo đợt 3](../../docs/P0-04-BATCH-3.md).

Đợt 2 đã triển khai: Guest được sửa giỏ; Thanh toán yêu cầu Auth rồi về giỏ để xem lại. Checkout/private routes và COD Store có guard; xem [báo cáo đợt 2](../../docs/P0-04-BATCH-2.md).

## Ghi chú lịch sử của bản mock và các đợt kiểm thử

Đăng nhập mock dùng `nguyenvan.a@example.com` / `0901234567` (A) hoặc `nguyenvan.b@example.com` / `0901234568` (B). Mật khẩu bất kỳ không rỗng, chỉ dùng giá trị thử nghiệm; mock không lưu mật khẩu. Email/số điện thoại mới phải qua Đăng ký để tạo ID riêng trong RAM. Fixture cũ thuộc A tường minh; B và người đăng ký mới không nhận hồ sơ, địa chỉ hoặc đơn của A. Nền tảng identity/session: [báo cáo đợt 1](../../docs/P0-04-BATCH-1.md).

Phạm vi mới: sản phẩm vật lý; đã bỏ Blog, sản phẩm số, thư viện số và checkout số. Giữ Chatbot/Custom ở trạng thái hiện có. COD mock tạo đơn RAM; chuyển khoản chỉ QR/preview, chưa tạo đơn hoặc xác nhận tiền. VNPay chưa tích hợp. Báo cáo và giới hạn: [FE-SCOPE-CLEANUP.md](../../docs/FE-SCOPE-CLEANUP.md).

Voucher: public campaign/usage riêng, candidate/evaluation/quote kỹ thuật, exit command R1 và provider shipping R2 đã có. R3 (báo cáo nội bộ) thêm “Không dùng voucher” trong Ví, gọi R1 và về Cart với pricing legacy sau exit; không mất draft/giỏ hoặc tự đặt đơn. Shared demo provider đã nối vào entrypoint mặc định; Payment xem quote, chưa nối COD voucher mới. COD voucher mới vẫn bị safety gate chặn; LEN50 và phí legacy chỉ là fixture. Không có payment API hoặc quota/stock transaction có thẩm quyền tại Flutter.

Entrypoint demo có ba voucher DEMO R4:

```powershell
flutter run -t lib/main_voucher_demo.dart -d <device-id>
```

Ba campaign DEMO không code (fixed10k, percent33,33% cap5k, capped ship10k) và gross17k/eligible12k đã được duyệt chỉ cho demo, clock T0 cố định; không chính sách vận hành. Ví–Evaluator–Quote dùng cùng bundle/provider. Nếu thiếu địa chỉ: Dùng ngay giữ candidate → về Cart → nhập địa chỉ ở form checkout hiện có → Back về Cart/Ví và Dùng ngay lại; không tự áp hoặc đặt đơn. Sau thay đổi bootstrap này cần hot restart hoặc dừng/chạy lại; hot reload không chạy lại main. Target main_voucher_demo.dart cũ gọi cùng bootstrap. Xem R4 (báo cáo nội bộ) về cấu hình/giới hạn. 829 tests PASS và debug APK target demo build thành công; chưa native smoke/release. Gate COD voucher mới giữ nguyên; các bước hiển thị/guard R5/FE-01–04 đã tiếp nối sau mốc R4.

R5 (báo cáo nội bộ) đã tiếp nối copy/breakdown: Cart ghi riêng giảm tiền hàng/phí ship; Review hiển thị gross ship, giảm ship và phần còn trả. Tổng lấy từ quote, không trừ ship lần hai; legacy và gate COD giữ nguyên. Kiểm chứng R5: 845 tests PASS, analyzer sạch; chưa build/native smoke mới. FE-01 (báo cáo nội bộ) nối quote đến Payment chỉ để xem và tăng bảo vệ COD legacy; COD voucher mới vẫn khóa.

- `lib/app/`: route và scope.
- `lib/features/`: auth, home, catalog, products, cart, checkout.
- `lib/shared/`: component dùng qua nhiều tính năng.
- Mỗi feature ghép màn trong `presentation/` từ các component ở `presentation/widgets/`.
- Màu nút theo từng vai trò P2, không đổi theme toàn cục để ép một màu.

Chạy từ thư mục này: `flutter pub get`, `flutter run -d <device-id>`. Kiểm tra: `flutter analyze` và `flutter test`.

Giỏ đã chọn/bỏ chọn từng dòng: tổng tiền và checkout theo phần được chọn; không chọn gì khóa Thanh toán. COD mock chỉ mua/xóa các dòng đã chọn, giữ phần còn lại; chưa thanh toán/backend thật. Lựa chọn lưu trong bộ nhớ, không persistence.

Nút Mua lại trong đơn Đã giao tra catalog và mở detail hiện tại để chọn lại số lượng/phân loại; đơn nhiều sản phẩm có hộp chọn. Không tự thêm dòng cũ vào giỏ, tạo đơn hoặc thanh toán. Có kiểm tra thiếu/hết hàng/ẩn và retry khi tải lỗi.

Sổ địa chỉ đã có xác nhận xóa dòng không mặc định, đổi mặc định trên card hoặc lưu form, khóa gửi/lỗi/retry; giữ draft checkout và đơn cũ. Giỏ/sổ địa chỉ/phương thức dùng chung checkbox nền trắng/viền và dấu tích nâu. Mọi thay đổi địa chỉ chỉ mock trong bộ nhớ.

Merino có sheet chọn biến thể P2: từ detail bấm Thêm vào giỏ → chọn màu/size/số lượng → xác nhận; Hủy/Back không đổi giỏ. Chỉ mock cấp sản phẩm, chưa tồn SKU thật.

Avatar đã mở lại theo yêu cầu: Sửa hồ sơ → Đổi ảnh đại diện → chọn từ thư viện → xem trước → Lưu. Ảnh đồng bộ ở Hồ sơ/Drawer trong bộ nhớ; Back/Hủy không commit. Có lỗi quyền/ảnh hỏng/lưu thử lại, Android lost-data phục hồi preview. Dùng image_picker 1.2.4, iOS có NSPhotoLibraryUsageDescription. Không camera/crop/upload/backend/persistence; app restart có thể về ảnh mẫu/placeholder. Sau thêm plugin cần dừng và chạy lại app, hot reload không nạp plugin native. Cần thử quyền/HEIC trên thiết bị thật; iOS cần macOS/Xcode.

C05 kiểm chứng: 321 test customer/33 shared qua, analyze customer sạch. Lượt APK debug đã dừng khi wrapper còn tải Gradle9.3.1-all chậm, chưa tới compile app; chưa xác nhận build Android hoặc chạy picker thật. Chạy lại `flutter build apk --debug` sau khi Gradle tải xong.

Ảnh đánh giá: Đơn Đã giao → Đánh giá → Thêm ảnh, tối đa5 JPG/PNG, mỗi ảnh5MB. Có preview/bỏ ảnh; Gửi đánh giá mới lưu cùng review mock. Lỗi giữ ảnh để thử lại, đổi sản phẩm không mang ảnh cũ. Danh sách/lọc Có hình ảnh hiển thị ảnh bộ nhớ; chưa upload/persistence. Trường hợp app bị hệ thống khởi động lại lúc chọn ảnh đánh giá cần chọn lại; không khôi phục nhầm sang avatar. C06:328 test toàn customer+1 test recovery riêng,36shared qua; analyze workspace sạch. Multi-picker native cần thử thực tế.

Xem [hướng dẫn dự án](../../README.md) và [bản đồ codebase](../../docs/CODEBASE.md).

P0-04: avatar recovery native sau restart không có owner RAM xác minh được nên không tự áp vào tài khoản đăng nhập đầu tiên. Chọn ảnh mới trong phiên vẫn hoạt động; kết quả picker phiên cũ bị bỏ qua.

FE-04 (báo cáo nội bộ) xác minh Catalog/variant/cart/checkout/COD legacy/history bằng tests và Android debug build; snapshot mã legacy được giữ, Source order sai ID/owner bị từ chối. Không có Customer Web target/browser smoke; Admin Web là phép kiểm riêng. Không đổi LEN50/campaign/COD gate hoặc thêm hủy đơn.

Theo yêu cầu mới 08/11/2026, đã bỏ dòng Tạm tính khỏi Cart. Giữ Tiền hàng, Tiền giảm giá và hướng dẫn nhỏ khi quote thiếu địa chỉ/phí ship, đang tải, lỗi hoặc stale. Tổng thanh toán đầy đủ vẫn ở Xem lại đơn hàng/Payment khi quote hợp lệ. Công thức voucher, phí legacy và khóa COD voucher mới giữ nguyên.

Ví voucher: card đo chiều cao theo nội dung riêng và dùng padding ngang nhỏ hơn ở màn hẹp. Copy ba voucher DEMO được rút gọn, vẫn giữ nhãn DEMO, min/cap và thông tin phí ship còn trả; typed rules/IDs/clock không đổi. Không giới hạn chiều cao hoặc thu nhỏ chữ để che nội dung khi người dùng phóng lớn chữ.
