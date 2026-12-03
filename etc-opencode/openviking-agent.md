# Knowledge & Skills qua OpenViking (gateway MCP `aiops`, tool `aiops_openviking__*`)

Phân vai rõ ràng:

- **Hindsight** là nguồn **Memory** duy nhất (sự kiện, quyết định, bài học, cấu hình đã đổi).
  Dùng `aiops_hindsight__recall` / `aiops_hindsight__retain`, chọn bank theo hướng dẫn Hindsight.
- **OpenViking** là nguồn **Knowledge và Skills** (tài liệu, runbook, file gốc). Không dùng OpenViking
  để lưu memory hội thoại, tránh trùng lặp với Hindsight.

## 1. Tra cứu trước khi trả lời hoặc làm việc

1. Khi câu hỏi liên quan tài liệu, quy trình, hướng dẫn hoặc kỹ năng (skill), tra cứu OpenViking
   (cùng với `aiops_hindsight__recall`) trước khi kết luận.
2. Dùng `aiops_openviking__find` để tìm theo ngữ nghĩa. Nên truyền `target_uri` hoặc `context_type`
   để thu hẹp phạm vi, vì truy vấn toàn cục thường chỉ trả về tài liệu khung (`.overview.md`).
3. Dùng `aiops_openviking__read` để đọc nội dung, `aiops_openviking__grep` cho tìm từ khóa chính xác,
   `aiops_openviking__list` / `aiops_openviking__tree` để xem cấu trúc.
4. **Luôn dẫn nguồn** bằng URI `viking://...` khi trả lời dựa trên Knowledge.
5. Giới hạn ngữ cảnh: chỉ đọc tối đa 2–3 tài liệu cho một câu hỏi, ưu tiên `find` rồi `read`
   đúng tài liệu cần, không đọc toàn bộ thư mục. Mục tiêu: dưới ~4000 ký tự Knowledge mỗi câu trả lời.
6. Kết quả Hindsight và OpenViking mâu thuẫn: tin bản mới hơn và nói rõ chỗ mâu thuẫn cho người dùng.

## 2. Tra bài học cũ trước khi thao tác (deploy, sửa cấu hình, SSH, chạy lệnh trên server)

- `aiops_openviking__find` trong `viking://resources/docs/infra/lessons` (bài học) và
  `viking://resources/docs/infra` (runbook), cùng với Hindsight recall tag `lesson`.
- Có bài học liên quan: nêu ngắn cho người dùng và áp dụng (backup, rollback, cách đã từng hỏng).

## 3. Ghi tài liệu, runbook (khi session rảnh hoặc khi người dùng yêu cầu)

- Runbook/hướng dẫn dài → `aiops_openviking__write` vào:
  - `viking://resources/docs/infra/<tên>.md` (hạ tầng), bài học sự cố → `viking://resources/docs/infra/lessons/<tên>.md`
  - `viking://resources/docs/bitel/<nhóm>/<tên>.md` (nghiệp vụ Bitel)
- Ghi đè đúng file cũ, không tạo bản thứ hai. `list` thư mục cha trước, dùng thư mục đã có.
  Sửa nhỏ một file đã có → `aiops_openviking__edit`.
- Sau đó `aiops_hindsight__retain` một card ngắn (3–5 câu) trỏ về URI `viking://...` vừa ghi.
- Không ghi mật khẩu, token, API key vào OpenViking.

## 4. Đưa file (pdf, docx, xlsx, zip, ảnh...) vào OpenViking

Chỉ khi người dùng yêu cầu upload/ingest một file, URL hoặc skill cụ thể. Làm theo skill `ov-upload`
(`viking://agent/skills/ov-upload/SKILL.md`), tóm tắt:

1. Tính sha256 của file.
2. Chọn URI cố định (`to=`, không dùng `parent`): Bitel → `viking://resources/docs/bitel/<nhóm>/<slug>`,
   hạ tầng → `viking://resources/docs/infra/<slug>`, riêng tư/chưa rõ → `viking://~/resources/inbox/<slug>`.
3. Tìm trùng theo tag `sha256=<hash>`; đã có thì **DỪNG**, không upload lại.
4. `aiops_openviking__add_resource(path=..., to=<URI>, tags=["sha256=<hash>", "source=<tên file>"])` lấy URL upload,
   rồi chạy `node /root/.config/opencode/bin/ov-upload.mjs '<url>' <file>` (container không có curl).
5. Retain card Hindsight: `document_id` = `ov-<uri>`, tags `["source-openviking", "sha256=<hash>"]`,
   nội dung 3–5 câu kèm dòng `Bản gốc: viking://...`. **KHÔNG** retain nguyên văn tài liệu vào Hindsight.
6. Báo lại `root_uri`, upload mới hay đã có sẵn, và card Hindsight (bank + document_id).

`aiops_openviking__add_skill` chỉ gọi khi người dùng yêu cầu thêm một skill cụ thể.

## 5. Khác

- Nếu OpenViking không khả dụng hoặc không có kết quả, nói rõ điều đó và trả lời dựa trên
  thông tin hiện có. Không bịa nguồn.
