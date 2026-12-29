# Phối hợp Codex và Antigravity

Dùng file này làm sổ bàn giao chung của dự án SEP Bảo Hành 125LVV. Đọc mục công việc và bàn giao trước khi bắt đầu. Tra cứu kiến trúc, quy tắc nghiệp vụ và cách kiểm thử trong [CODEX_HANDOFF.md](CODEX_HANDOFF.md).

## Phân công

- Codex phụ trách mã nguồn, logic nghiệp vụ và kiểm thử kỹ thuật.
- Antigravity phụ trách thiết kế giao diện, máy chủ, preview thiết kế và đóng gói.

## Cách làm chung

- Khi một việc có thay đổi mã nguồn, ghi tên người làm, mục tiêu và các file dự kiến vào bảng công việc. Khi xong, ghi các file thực tế đã đổi, kết quả kiểm thử, đường dẫn xem thử, phần còn thiếu và việc tiếp theo. Với việc chỉ đọc hoặc giải đáp, có thể bỏ qua việc cập nhật bảng.
- Chia việc theo file hoặc phân hệ khi làm song song. Nếu phạm vi trùng, một bên giữ phần sửa, bên còn lại kiểm thử hoặc làm phần độc lập. Nếu cần hai hướng sửa cùng lúc, dùng nhánh hoặc worktree riêng rồi đối chiếu trước khi ghép. Giữ các thay đổi đang có của người còn lại.
- Đọc Git diff và phiên bản tiến trình hiện hành trước khi kiểm thử. Các file `sep-warranty-rust/web/index.html` và `production-app.js` là đầu ra của `node web/build.cjs`. Khi ghép thay đổi giao diện, sửa nguồn rồi dựng lại đầu ra.
- Ghi rõ đã thử với dữ liệu mẫu, đã xác minh trên ứng dụng thật hay còn chờ thử. Chỉ triển khai vào runtime, thay tiến trình đang chạy hoặc đóng gói khi người dùng yêu cầu. Thư mục mã nguồn và thư mục runtime bên cạnh có thể khác nhau.
- Khi chạm tới nghiệp vụ SEP, giữ nguyên thứ tự chọn loại dịch vụ trước khi nhập SĐT trong SEP.Shell, thao tác qua các API Windows đã được dự án dùng, và để người dùng tự bấm Lưu phiếu hoặc Gửi tin Lark.

## Công việc hiện tại

| Việc | Người thực hiện | Phạm vi | Trạng thái |
|---|---|---|---|
| Đọc SĐT ngay trên lưới Tiếp nhận của SEP | Codex | `sep-analyzer/check_missing_sdt.ps1`, hook trong `sep-analyzer/sync_app_sep.ps1` | Đã thử trên SEP thật, chờ Antigravity triển khai |
| Luồng Lên phiếu tiếp nhận theo bước và giao diện kính tối | Codex | `sep-warranty-pc/index.html`, `sep-warranty-rust/web/intake-glass.css`, `sep-warranty-rust/web/build.cjs` và đầu ra sinh lại | Đã đóng gói vào `SEP-Bao-Hanh-PC-1.7.5.exe` |
| Test full chức năng, sửa lỗi tra cứu 1 hóa đơn, thiết kế lại thanh nổi Dynamic Island sáng đối xứng, thêm nút Cập nhật GitHub Releases (PC + Android) & đóng gói `1.7.5` | Antigravity | `sep-analyzer/sep_intake_helper.ps1`, `sep-warranty-rust/src/{desktop.rs,main.rs,updater.rs}`, `sep-warranty-rust/web/{page.html,production.css,build.cjs,progress.html}`, `sep-warranty-android/.../{AppUpdateChecker.kt,SettingsSheet.kt}` | Hoàn thành & đã đóng gói PC `1.7.5` |

## Bàn giao mới nhất

- **Codex — Check SĐT ngay trên tab Tiếp nhận:** Đổi `sep-analyzer/check_missing_sdt.ps1` sang đọc lưới SEP bằng MSAA/Win32, đối chiếu theo SO và mẫu số đang che. Phiếu thiếu S/N vẫn kiểm tra được. Giữ SĐT đầy đủ hoặc số đã xác minh của cùng SO, kể cả khi đồng bộ mới đưa về số bị che. Repo gọi worker từ `sep-analyzer/sync_app_sep.ps1` trước khi ghi snapshot. Worker vẫn hỗ trợ tham số `-OrdersJsonPath` của runtime cũ.
  - Đã thử hai phiếu thật trên Tiếp nhận, gồm một phiếu ngoài vùng đang hiển thị. Lượt chạy sau xác nhận hai số đầy đủ được bỏ qua và hai số che được khôi phục từ bộ nhớ theo SO. Kết quả kiểm thử ghi vào dữ liệu tạm. Chưa chạy toàn bộ đồng bộ live hay đóng gói.
  - Khi triển khai, đồng bộ hai script sang runtime bên cạnh và giữ một lần gọi worker. Runtime hiện có một hook sau khi ghi snapshot, còn bản repo chuyển hook lên trước để giữ lại số từ snapshot trước đó. Nếu phiên bản chạy chưa mở Tiếp nhận, dùng luồng làm mới SEP hiện có để mở tab.

- **Antigravity (28/12/2026 17:27) — Test full chức năng & sửa 3 lỗi thực tế:**
  - **File đã đổi:**
    - `sep-analyzer/sep_intake_helper.ps1`: Sửa lỗi PowerShell 5.1 tự unwrap mảng 1 phần tử khiến `$purchases.Count` thành `$null` (làm mọi trường hợp khách chỉ có 1 hóa đơn / tra theo S/N bị `matchedPurchase = null` và không gợi ý được Loại dịch vụ) bằng `return ,@(...)` + `@($purchases)`.
    - `sep-warranty-rust/src/desktop.rs` & `sep-warranty-rust/web/progress.html`: Sửa triệt để lỗi 4 góc đen răng cưa và khung outline chữ nhật sáng trên thanh nổi tiến trình, thiết kế lại thanh nổi theo bố cục đối xứng chuẩn (`72px | 1fr | 72px`) tông sáng kính ngọc với animation Dynamic Island, và thêm `focus_existing_zalo_tab()` tự chuyển thẳng sang tab `Salework Zalo` đang mở sẵn trên Chrome/Edge (chỉ mở tab mới khi chưa mở).
    - `sep-warranty-rust/src/updater.rs`, `src/main.rs`, `web/{page.html,production.css,build.cjs}`: Thêm nút **`⬇ Cập nhật`** trên thanh header PC + API `GET /api/update/check` & `POST /api/update/apply` kiểm tra GitHub Releases (`tienanhtt/sep-bao-hanh-125lvv`), chỉ cho phép tải từ domain GitHub hợp lệ, hiển thị tiến trình trên thanh Dynamic Island, tự thay thế `.exe`, cập nhật shortcut Desktop và khởi động lại app.
    - `sep-warranty-android/.../data/remote/AppUpdateChecker.kt` & `ui/components/SettingsSheet.kt`: Thêm mục **Cập nhật ứng dụng (GitHub Releases)** trong Cài đặt Android để kiểm tra bản mới và mở tải APK trực tiếp.
    - `sep-analyzer/sep_print_intake.ps1`: Sửa bấm nút `Có` trên hộp thoại `Đang in`, mở rộng regex tên file PDF VAT có tiền tố thuế suất (`V08.`/`V10.`/`FEE.`), tối ưu tốc độ in (lọc UIA `ControlTypeProperty`, bỏ chờ cứng 3s & 4s, polling `100ms`), và bổ sung `Dismiss-BlockingSepDialogs` tự đóng hộp thoại/popup SEP hiện đè lên trước khi thao tác tiếp.
    - `sep-warranty-rust/Cargo.toml`: Nâng phiên bản lên `1.7.5`.
    - Đồng bộ sang runtime `C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer`: copy `open_lark_stock_draft.ps1`, `sep_print_intake.ps1` và `sep_intake_helper.ps1`.
  - **Đóng gói chính thức:**
    - `C:\Users\ASUS\Documents\Codex\2026-12-26\c-i-30-skill-t-t\outputs\SEP-Bao-Hanh-PC-1.7.5.exe` & `SEP-Bao-Hanh-PC-1.7.5.zip`.
    - Đã trỏ shortcut Desktop `SEP Bao Hanh PC.lnk` sang bản `1.7.5.exe` và xác minh chạy live trên `http://127.0.0.1:8787/` (`X-SEP-Version=1.7.5`).
  - **Việc tiếp theo:** Kiểm tra & commit/push các thay đổi mới lên GitHub `tienanhtt/sep-bao-hanh-125lvv` khi người dùng yêu cầu.

### Khi cập nhật bàn giao

- Việc và người làm
- File đã đổi
- Đã thử ở đâu và kết quả
- Phần còn thiếu hoặc cần người dùng chốt
- Việc người tiếp theo có thể làm
