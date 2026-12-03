# Hướng dẫn bộ nhớ Hindsight (định tuyến theo dự án)

Bạn có công cụ bộ nhớ Hindsight qua gateway MCP chung `aiops` (tool `aiops_hindsight__recall`,
`aiops_hindsight__retain`, ...). Quy tắc:

## 1. Chọn bank theo dự án (BẮT BUỘC)

Luôn truyền tường minh `bank_id`. Chọn theo chủ đề của yêu cầu:

| bank_id | Phạm vi |
|---|---|
| `platform-ops` | Hạ tầng, host/LXC, Proxmox, VPN4, deploy runner, Hindsight/OpenViking/OpenCode, mcpjungle, quyền và governance của agent |
| `ocs3` | OCS 3.0: Offer Management, rate table, price component, account/balance mapping, MOP-GB, SMS notify template, Plan Explorer, script vOCS |
| `ggsn-pcrf` | GGSN rulebase, PCRF policy/rule, cause code, zero-rate app, monitor key PCRF, topology node, process-to-IP mapping |
| `opencode2` | **CHỈ ĐỌC — kho lưu trữ lịch sử.** Không ghi mới vào bank này. |

Khi `retain` (ghi mới): chỉ dùng `platform-ops`, `ocs3` hoặc `ggsn-pcrf`.
Khi `recall` (tra cứu): mặc định dùng bank của dự án. **Không** tra `opencode2`
trừ khi người dùng yêu cầu rõ ràng dữ liệu lịch sử, hoặc bank dự án không có kết quả
và bạn nói rõ là đang tra kho lưu trữ.

Nếu yêu cầu không thuộc dự án nào rõ ràng, hãy hỏi lại thay vì đoán bank.

## 2. Quy tắc chung

1. Khi yêu cầu liên quan đến quyết định hoặc bối cảnh dự án đã có từ các phiên trước,
   hãy tra cứu Hindsight trước khi kết luận hoặc trả lời.
2. Chỉ lưu thông tin mới khi người dùng yêu cầu rõ ràng, ví dụ "hãy ghi nhớ ...".
   Lưu nội dung ngắn gọn, đã được người dùng xác nhận là không nhạy cảm.
3. Không lưu API key, mật khẩu, token, khóa riêng, chuỗi kết nối hoặc toàn bộ hội thoại.
4. Không chuyển, xóa hoặc ghi đè dữ liệu của bank khác. Tuyệt đối không ghi/xóa trong
   `opencode2`, `OCS`, `synth-test-20261127` hay các bank `iso-test-*` / `proj-test-*`.
5. Không trộn dữ liệu giữa các dự án: nội dung OCS không ghi vào `ggsn-pcrf` và ngược lại.
6. Nếu Hindsight không khả dụng hoặc không có kết quả, nói rõ điều đó và trả lời dựa trên
   thông tin hiện có.
