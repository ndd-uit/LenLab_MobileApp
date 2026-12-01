# Tài liệu bàn giao LENLAB

- [Bản Word BE + FE + ERP](LENLAB_Ban_giao_BE_FE_ERP_2026-12-01.docx): chức năng, hợp đồng API, migration, thay đổi Flutter, ERP, kết quả kiểm tra và tồn đọng.
- [Danh mục 90 route API](api-inventory.json): method, path, quyền, HTTP success và file controller.
- [Metadata quản trị](admin-resources.json): resource và field được API quản trị cho phép.

Đây là bản chụp source ngày 01/12/2026. Các kết quả test trong Word là kết quả của các lượt triển khai đã ghi rõ, không phải chứng nhận tất cả luồng đã được nghiệm thu. Mục 14 trong Word liệt kê phần còn thiếu; phần thanh toán do người được phân công phụ trách.

## Đường dẫn sau khi gom vào Git

Word dùng bố cục workspace cũ `Mobile/{LenLab_MobileApp,lenlab-backend,lenlab-erp}`. Trong repo này:

| Đường dẫn cũ tính từ Mobile | Đường dẫn từ root repo |
| --- | --- |
| `LenLab_MobileApp/apps/...` | `apps/...` |
| `LenLab_MobileApp/packages/...` | `packages/...` |
| `lenlab-backend/...` | `lenlab-backend/...` |
| `lenlab-erp/...` | `lenlab-erp/...` |

File cấu hình mẫu ở backend đã được bổ sung Google/SePay/email, chỉ chứa placeholder và mặc định `USE_MOCK_DATA=false`. Vì vậy ghi chú trong Word về `.env.example` cũ không còn áp dụng cho bản đã gom vào Git. Các script catalog và server ERP cũng đã sửa đường dẫn để tìm `packages/lenlab_shared` ngay trong repo.

Nhận secret, mật khẩu admin và cấu hình môi trường qua chủ dự án. Tài liệu gốc BA và báo cáo Git nội bộ không thuộc gói bàn giao này.
