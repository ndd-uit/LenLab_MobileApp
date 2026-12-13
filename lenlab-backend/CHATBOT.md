# Chatbot LENLAB

Flutter gọi NestJS; chỉ backend giữ `GEMINI_API_KEY` và truy cập Supabase.
Chatbot hiện hỗ trợ tư vấn sản phẩm đang bán, FAQ và hội thoại tiếp nối.
Không tạo đơn, xác nhận thanh toán, nhận đặt theo mẫu hay tính nguyên liệu.

## Cấu hình và migration

- Tạo khóa Gemini Developer API tại [Google AI Studio](https://aistudio.google.com/apikey).
- Cấu hình `GEMINI_API_KEY`, tùy chọn `GEMINI_MODEL` trong môi trường backend. Model chính mặc định là `gemini-3.1-flash-lite`. Khởi động lại backend sau khi đổi môi trường; Render cần Save/redeploy.
- `GEMINI_FALLBACK_MODELS` mặc định `gemini-3.5-flash-lite,gemini-3.6-flash,gemini-3.8-flash`: tối đa ba dự phòng theo thứ tự, chỉ chuyển khi model trước quá tải, timeout, lỗi server hoặc hết quota. Đặt `off` để tắt; biến cũ `GEMINI_FALLBACK_MODEL` vẫn được nhận nếu chưa đặt biến mới. Không tự bật billing hoặc thay tài khoản/khóa để tăng quota.
- Chạy migration [chatbot_product_cards](supabase/migrations/20261211032555_chatbot_product_cards.sql) trước khi chạy backend mới. Migration thêm `chat_messages.product_ids` với tối đa 3 ID mỗi tin nhắn và index lịch sử; giữ nguyên RLS và quyền truy cập hiện có.
- Áp migration này một lần; không chạy lại cùng nội dung bằng cả SQL Editor và công cụ migration.
- Chạy thêm [chatbot_request_idempotency](supabase/migrations/20261211100703_chatbot_request_idempotency.sql) trước backend mới. Bảng receipt và ba RPC chỉ cho phép `service_role`, RLS chặn truy cập trực tiếp từ client. Migration bổ sung tương thích backend cũ.
- Dùng `USE_MOCK_DATA=false` khi kiểm tra với dữ liệu dự án. Không có khóa/hết quota/lỗi provider thì API báo lỗi, không tự tạo câu trả lời mẫu.

## Luồng dữ liệu

1. `POST /api/chatbot/conversation` nhận câu hỏi; JWT xác định tài khoản. `sessionId` từ client không được dùng để chọn người sở hữu lịch sử.
2. FAQ đang bật được ưu tiên khi khớp rõ câu hỏi/cụm từ khóa. Câu hỏi kết hợp tìm mua và chính sách đi qua bước tra cứu, không bị mất ý định tìm sản phẩm.
3. Dùng tối đa 12 tin nhắn gần nhất của tài khoản để hiểu câu hỏi tiếp nối. Gemini chọn tối đa 3 lời gọi hàm chỉ đọc: `searchProducts`, `getProductOptions`, `lookupFaq`. Backend kiểm tra tham số rồi truy vấn sản phẩm đang bán theo tên, ngân sách và phân loại còn hàng. Mỗi lần tìm trả tối đa 8 sản phẩm; không còn cắt 60 sản phẩm đầu theo tên rồi gửi cả catalog. Không gửi thông tin đơn hàng, mật khẩu hoặc ghi chú quản trị đến Gemini.
4. Gemini trả JSON `reply` và `productIds`. Backend chỉ chấp nhận tối đa 3 ID trong catalog đã cung cấp, rồi đọc lại sản phẩm. Với tra cứu sản phẩm, `chat.presenter.ts` dựng lại tên, giá và phân loại từ lần đọc mới này; không sao chép giá/tên trong văn bản model. Câu hỏi kết hợp chính sách chỉ nối nội dung FAQ đã tra được.
5. Customer gửi `requestId` UUID v4; thử lại cùng nội dung trong màn chat giữ nguyên ID, đổi nội dung hoặc gửi thành công thì tạo ID mới. Backend claim receipt theo tài khoản + ID, lease 60 giây, không giữ transaction khi chờ Gemini. RPC hoàn tất lưu cặp hỏi/đáp và toàn bộ kết quả trong cùng transaction. Nếu mất HTTP response, gửi lại nhận đúng kết quả đã lưu, kể cả sau khi backend khởi động lại; không gọi Gemini hoặc insert thêm. ID cũ với nội dung khác trả 409. Hai yêu cầu cùng ID chỉ một yêu cầu được xử lý. Customer loại bỏ dòng trùng ID nếu đã tải chúng từ lịch sử. App cũ không gửi `requestId` vẫn hoạt động nhưng chưa có bảo đảm chống gửi trùng này. ID chờ chỉ giữ trong bộ nhớ màn chat; đóng/mở lại màn rồi tự gõ lại được coi là lần gửi mới.
6. `GET /api/chatbot/history?page=true` trả `{messages,nextCursor}`: 30 tin mới nhất, hiển thị theo thứ tự thời gian. Tải tin cũ bằng `&before=<nextCursor>`; cursor dùng thời điểm và ID nên tin mới không làm dịch trang. JWT luôn xác định chủ hội thoại, không lấy user ID từ cursor. Không có `page=true` vẫn trả danh sách tương thích app cũ, giới hạn 30 tin mới nhất.
7. Card lấy lại tên, ảnh, giá/tồn hiện tại; sản phẩm đã ẩn/hết hàng không còn card. Flutter dùng `CatalogProductCard.featured`, bấm mở `/product` theo ID. Có nút Xem tin cũ; sau POST thành công nối trực tiếp cặp hỏi/đáp đã lưu, không tải toàn bộ lịch sử. Luồng nhắn nhân viên giữ endpoint/polling riêng.

## Tổ chức mã và giới hạn gọi

- `chatbot.service.ts`: điều phối FAQ → chọn hàm → đọc dữ liệu → trả lời → lưu cặp tin.
- `gemini.service.ts`: adapter Google GenAI SDK (`@google/genai`). Thinking minimal, riêng `gemini-3.8-flash` dùng low vì không hỗ trợ minimal. Một vòng chọn hàm và một vòng tạo câu trả lời; FAQ khớp rõ không gọi Gemini.
- `gemini-recovery.ts`: chuyển model, cooldown và ngân sách lời gọi. Model trả lời thành công ở vòng chọn hàm tiếp tục được dùng ở vòng trả lời. Cả hai vòng chia sẻ tối đa 6 lời gọi thực tế và deadline 22 giây. Chỉ có một lượt retry ngắn 400–600 ms cho lỗi server; không retry ngay 429 hoặc timeout. SDK retry bị tắt để không nhân số lượt gọi ngầm. Lỗi 400/401/403/404 dừng để xử lý cấu hình, không thử lần lượt toàn bộ model.
- Sau lỗi tạm thời hoặc quota, tạm nghỉ model đó 60 giây; quota theo ngày được nhận diện sẽ nghỉ đến nửa đêm giờ Pacific theo quy tắc Google. Lượt chat sau bỏ qua model đang nghỉ. Khi hết thời gian, thử lại từ model chính. Không lưu câu trả lời giả nếu cả chuỗi thất bại. Log chỉ ghi model/stage/status/nhóm nguyên nhân, không ghi khóa, prompt hoặc phản hồi gốc.
- `chat.tools.ts`: danh sách hàm chỉ đọc và kiểm tra tham số; không nhận SQL, URL tùy ý hoặc thao tác ghi từ model.
- `chat.repository.ts`: truy vấn Supabase, lịch sử riêng theo tài khoản, cursor và ghi cặp tin.
- `chatbot-context.ts`: định dạng dữ liệu công khai, giá theo phân loại và kiểm tra JSON/ID.
- Nest Throttler: tối đa 12 yêu cầu/phút/tài khoản, 6/phút/IP khách vãng lai; ngân sách chung 30 yêu cầu HTTP/phút, tối đa 4 yêu cầu AI đồng thời. Đây là hạn mức HTTP, khác số lượt gọi Google. `GeminiRecovery` còn giữ cửa sổ trượt 60 giây cho từng model, tính cả lỗi và retry: Lite tối đa 12 lượt, Flash tối đa 4 lượt; chừa khoảng trống dưới hạn mức dự án hiện tại 15/5 RPM. Hết chỗ ở một model thì chuyển model tiếp theo; hết cả chuỗi báo bận. HTTP 429 có thông báo tiếng Việt và header Retry-After theo tên throttler. Endpoint tính nguyên liệu cũ đã gỡ (404).
- Các vòng Gemini chia sẻ deadline 22 giây; truy vấn DB của lượt trả lời dùng hạn chót 25 giây. Không lưu cặp tin nếu provider trả lỗi. Lỗi API lồng `error.message` được Customer hiển thị đúng, draft được giữ để thử lại.
- Render tự tin cậy một proxy khi `RENDER=true`; không đọc trực tiếp header X-Forwarded-For do client tùy ý gửi.

`POST /api/chatbot/message` vẫn là hỏi đáp công khai không lưu lịch sử; không đọc lịch sử của tài khoản khác.

## Giới hạn và kiểm tra

- Phần tư vấn sản phẩm dùng mẫu câu backend dựng từ dữ liệu thật. Hội thoại chung vẫn do Gemini tạo, chưa có bảo đảm mọi câu chữ AI đều chính xác. Giá trên câu trả lời là ảnh chụp tại thời điểm gửi; tải lại card/lịch sử lấy giá hiện tại. Replay request đã hoàn tất trả nguyên kết quả gốc, không cập nhật lại giá của receipt.
- Tra cứu tên dùng từ khóa tiếng Việt do model chọn, chưa phải tìm kiếm ngữ nghĩa/vector và chưa bao phủ mọi cách gọi sản phẩm.
- Hạn mức/khóa ở RAM phù hợp một instance Render. Trước khi tăng replica cần storage hạn mức và khóa dùng chung; khởi động lại sẽ đặt lại bộ đếm. Đây là giới hạn lượt gọi/token, không phải giới hạn hóa đơn cứng của nhà cung cấp.
- Quota Google tính theo dự án, nên lượt gọi từ AI Studio, máy local hoặc ứng dụng khác vẫn có thể làm API trả 429 dù bộ đếm của instance Render chưa đầy. Kiểm tra [hạn mức hiện tại](https://aistudio.google.com/rate-limit) thay vì coi thông số mặc định là cố định. Ảnh thống kê 28 ngày hiển thị mức đỉnh trong kỳ, không phải số lượt ngay lúc xem.
- FAQ quản lý qua API/SQL hiện có; chưa bổ sung màn quản lý FAQ Admin trong đợt này.
- Test backend kiểm tra ngữ cảnh riêng tư, giá phân loại, dữ liệu ẩn/hết hàng, ID bịa, lỗi Gemini/DB, cursor, hạn mức HTTP và gửi đồng thời. Widget test kiểm tra card/điều hướng, chữ lớn, Enter/gửi trùng, giữ draft, tải tin cũ không lặp và nối phản hồi không GET lại.
- Kiểm thử Gemini thật cần khóa hợp lệ và model có quota. Kết quả với provider thay thế trong test không được ghi là đã thử Gemini thật.

Trong lượt kiểm tra DB trước migration, advisor đã có cảnh báo `rls_auto_enable()` cho phép gọi bởi `anon`/`authenticated`; migration chatbot không tạo hoặc thay đổi hàm này. Xem [hướng xử lý cảnh báo hàm SECURITY DEFINER](https://supabase.com/docs/guides/database/database-linter?lint=0028_anon_security_definer_function_executable). Các bảng RLS không có policy là mô hình hiện tại chỉ truy cập qua backend service role.

## Tra cứu sản phẩm và FAQ bằng RAG

Áp dụng [chat_knowledge](supabase/migrations/20261213150000_chat_knowledge.sql) trước khi bật tra cứu vector. Backend dùng GEMINI_API_KEY và GEMINI_EMBEDDING_MODEL (mặc định gemini-embedding-2, 768 chiều). Mỗi lần khởi động và sau mỗi 5 phút, backend lập chỉ mục cho sản phẩm đang bán còn hàng và FAQ đang bật khi nội dung thay đổi hoặc thiếu vector. Lịch sử trò chuyện không nằm trong chỉ mục.

Câu hỏi rõ loại hàng hoặc khớp FAQ có thể được xử lý trực tiếp. Với yêu cầu mở, backend kết hợp từ khóa và độ tương đồng vector rồi đọc lại giá, phân loại và tồn kho khi tạo thẻ. Khi dịch vụ embedding lỗi, hệ thống vẫn tìm theo từ khóa. Đặt CHAT_EMBEDDINGS=false để tắt đồng bộ và gọi embedding. Không cần xóa chỉ mục.

Chạy npm test -- src/chatbot để kiểm tra bằng dữ liệu mô phỏng. Sau khi triển khai, thử hỏi về quà treo balo dưới 50k, giữ ấm cổ và chính sách đổi trả. Để kiểm tra câu hỏi tiếp nối, đăng nhập và hỏi thêm “còn cái khác k” sau gợi ý đầu tiên.
