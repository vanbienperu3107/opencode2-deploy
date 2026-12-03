# Hướng dẫn bộ nhớ Hindsight (định tuyến bank qua hindsight-proxy)

Bạn có công cụ bộ nhớ Hindsight qua gateway MCP chung `aiops` (tool `aiops_hindsight__recall`,
`aiops_hindsight__retain`, ...). Mọi lệnh đi qua hindsight-proxy; proxy tự định tuyến bank.
Chi tiết: `viking://resources/docs/infra/hindsight-bank-routing.md`.

## 1. Tra cứu bộ nhớ TRƯỚC khi trả lời hoặc làm việc

- Gọi `aiops_hindsight__recall` với câu hỏi/chủ đề, **KHÔNG truyền `bank_id`**: proxy tìm song song
  mọi bank (kể cả archive `opencode2`), loại trùng và gắn nhãn `bank` cho từng kết quả.
- Đồng thời tra OpenViking (`aiops_openviking__find` / `read`) theo hướng dẫn OpenViking.
- Kết quả hai bên mâu thuẫn: tin bản mới hơn, nêu rõ chỗ mâu thuẫn cho người dùng.
- Dữ liệu nghiệp vụ Bitel (OCS/VOCS/Oracle/MySQL): tra bộ nhớ trước, sau đó mới query MySQL/Oracle
  (chỉ đọc) để xác nhận số liệu hiện tại.

## 2. Tra bài học cũ TRƯỚC khi thao tác (deploy, sửa cấu hình, SSH, chạy lệnh trên server)

- `aiops_hindsight__recall` "bài học / lesson / incident + <hệ thống hoặc host>" và recall với `tags: ["lesson"]`.
- Có bài học liên quan: nêu ngắn cho người dùng và áp dụng (backup, rollback, cách đã từng hỏng).
- Sự cố mới hoặc cách làm sai đã sửa được: ghi lại thành bài học (mục 3, tag `lesson`).

## 3. Cập nhật bộ nhớ khi session rảnh hoặc khi người dùng yêu cầu

`aiops_hindsight__retain` cho sự kiện, quyết định, bài học, cấu hình đã đổi:

- Mỗi chủ đề 1 document, `document_id` dạng `[a-z0-9-]` có ngày (vd `oracle-mcp-deploy-20261203`).
- `bank_id` chọn theo mô tả tham số của tool:

| bank_id | Phạm vi |
|---|---|
| `platform-ops` | Hạ tầng, công cụ, MCP, SSH, triển khai (kể cả công cụ nối vào hệ thống Bitel) |
| `ocs3` | Bitel OCS/VOCS: dữ liệu, schema, nghiệp vụ, provisioning, sự cố |
| `ggsn-pcrf` | GGSN rulebase, PCRF policy, Gx |
| (bỏ trống) | Không thuộc dự án nào → proxy ghi vào `common` (tag `routed-default`, sẽ được tự phân loại) |

- **Không ghi vào `opencode2`** (archive chỉ đọc; proxy chuyển sang `common`). `bank_id` lạ bị từ chối.
- Nội dung ngắn, tối đa 4000 ký tự (proxy từ chối dài hơn), ghi rõ: làm gì, ở đâu (host/đường dẫn),
  kết quả, backup/rollback. Bài học thêm tag `lesson`.
- Không ghi mật khẩu, token, API key, chuỗi kết nối hoặc toàn bộ hội thoại.
- Cập nhật một document đã có: dùng lại `document_id` kèm `update_mode="replace"`.
- Tài liệu/runbook dài: ghi vào OpenViking, Hindsight chỉ giữ card ngắn trỏ về URI `viking://`
  (xem hướng dẫn OpenViking). Không retain nguyên văn tài liệu.
- Nếu `retain` timeout, đừng gửi lại mù quáng: kiểm tra bằng recall/list_documents trước.

## 4. Khác

- Nếu Hindsight không khả dụng hoặc không có kết quả, nói rõ điều đó và trả lời dựa trên
  thông tin hiện có.
