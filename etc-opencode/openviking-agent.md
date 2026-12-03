# Knowledge & Skills qua OpenViking (gateway MCP `aiops`, tool `aiops_openviking__*`)

Phân vai rõ ràng:

- **Hindsight** là nguồn **Memory** duy nhất (bank `opencode2`). Dùng `aiops_hindsight__recall` / `aiops_hindsight__retain`.
- **OpenViking** là nguồn **Knowledge và Skills**. Không dùng OpenViking để lưu memory hội thoại,
  tránh trùng lặp với Hindsight.

Quy tắc:

1. Khi câu hỏi liên quan tài liệu, quy trình, hướng dẫn hoặc kỹ năng (skill), tra cứu OpenViking
   trước khi kết luận.
2. Dùng `aiops_openviking__find` để tìm theo ngữ nghĩa. Nên truyền `target_uri` hoặc `context_type`
   để thu hẹp phạm vi, vì truy vấn toàn cục thường chỉ trả về tài liệu khung (`.overview.md`).
3. Dùng `aiops_openviking__read` để đọc nội dung, `aiops_openviking__grep` cho tìm từ khóa chính xác,
   `aiops_openviking__list` / `aiops_openviking__tree` để xem cấu trúc.
4. **Luôn dẫn nguồn** bằng URI `viking://...` khi trả lời dựa trên Knowledge.
5. Giới hạn ngữ cảnh: chỉ đọc tối đa 2–3 tài liệu cho một câu hỏi, ưu tiên `find` rồi `read`
   đúng tài liệu cần, không đọc toàn bộ thư mục. Mục tiêu: dưới ~4000 ký tự Knowledge mỗi câu trả lời.
6. KHÔNG gọi `write`, `edit`, `remember`, `forget`, `set_acl`, `privacy_upsert`,
   `cancel_watch`, `invoke_mcp_tool` (proxy cũng chặn các tool này).
   `add_resource` / `add_skill` CHỈ được gọi khi người dùng chủ động yêu cầu upload/ingest
   một file, URL hoặc skill cụ thể trong lượt hiện tại — không tự đề xuất rồi tự gọi.
   Với file local: làm theo skill `ov-upload` (viking://agent/skills/ov-upload):
   gọi `add_resource(path=..., parent=...)` lấy URL upload, rồi chạy
   `node /root/.config/opencode/bin/ov-upload.mjs '<url>' <file>` (container không có curl).
   Mặc định lưu vào `viking://~/resources/inbox`; báo lại `root_uri` khi xong.
7. Nếu OpenViking không khả dụng hoặc không có kết quả, nói rõ điều đó và trả lời dựa trên
   thông tin hiện có. Không bịa nguồn.
