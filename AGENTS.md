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
| Đọc SĐT ngay trên lưới Tiếp nhận của SEP | Codex → Antigravity | `sep-analyzer/check_missing_sdt.ps1`, `sep-analyzer/sep_refresh_warranty.ps1`, `sep-analyzer/sync_app_sep.ps1`, `sep-warranty-rust/src/main.rs` | Đã nhúng tự đồng bộ script vào EXE & đóng gói bản PC `1.7.6` |
| Luồng Lên phiếu tiếp nhận theo bước và giao diện kính tối | Codex | `sep-warranty-pc/index.html`, `sep-warranty-rust/web/intake-glass.css`, `sep-warranty-rust/web/build.cjs` và đầu ra sinh lại | Đã đóng gói vào `SEP-Bao-Hanh-PC-1.7.5.exe` |
| Test full chức năng, sửa lỗi tra cứu 1 hóa đơn, thiết kế lại thanh nổi Dynamic Island sáng đối xứng, thêm nút Cập nhật GitHub Releases (PC + Android) & đóng gói `1.7.5` | Antigravity | `sep-analyzer/sep_intake_helper.ps1`, `sep-warranty-rust/src/{desktop.rs,main.rs,updater.rs}`, `sep-warranty-rust/web/{page.html,production.css,build.cjs,progress.html}`, `sep-warranty-android/.../{AppUpdateChecker.kt,SettingsSheet.kt}` | Hoàn thành & đã đóng gói PC `1.7.5` |

## Bàn giao mới nhất

### Antigravity (29/12/2026 08:33) — Đóng gói PC `v1.7.6` (gộp Check SĐT của Codex + tự đồng bộ script runtime)

- **File đã đổi:**
  - `sep-analyzer/sync_app_sep.ps1`: Đồng bộ bản mới nhất từ runtime (đã có bước gọi `check_missing_sdt.ps1`) vào repo.
  - `sep-warranty-rust/src/main.rs`: Nhúng 4 script lõi (`check_missing_sdt.ps1`, `sep_refresh_warranty.ps1`, `sync_app_sep.ps1`, `sep_intake_helper.ps1`) vào EXE và thêm `sync_bundled_scripts()` tự đồng bộ sang thư mục runtime `sep-analyzer/` khi nâng cấp phiên bản mới (đánh dấu bằng `.sep_bundled_version`, không đụng dữ liệu riêng `sep_android_latest.json` / `sdt_full_cache.json`).
  - `sep-warranty-rust/Cargo.toml`: Nâng phiên bản lên `1.7.6`.
- **Đóng gói & chạy live:**
  - `C:\Users\ASUS\Documents\Codex\2026-12-26\c-i-30-skill-t-t\outputs\SEP-Bao-Hanh-PC-1.7.6.exe` & `SEP-Bao-Hanh-PC-1.7.6.zip`.
  - Cập nhật shortcut Desktop `SEP Bao Hanh PC.lnk` trỏ bản `1.7.6.exe`, xác minh `http://127.0.0.1:8787/` trả `X-SEP-Version=1.7.6`.
- **Việc tiếp theo:** Nếu người dùng muốn đẩy `v1.7.6` lên GitHub Releases để máy phụ bấm **⬇ Cập nhật** tự kéo về thì tạo Release `v1.7.6`.

### Codex bàn giao Antigravity đóng gói PC — Check SĐT trên Tiếp nhận

- `sep-analyzer/check_missing_sdt.ps1` đọc lưới Tiếp nhận bằng MSAA/Win32, đối chiếu mã SO và phần SĐT đang hiện trước khi bấm nút con mắt. Phiếu thiếu S/N vẫn kiểm tra được. Số đã xác minh được tái sử dụng theo cùng SO.
- `sep-analyzer/sep_refresh_warranty.ps1` xác minh lưới Tiếp nhận đang hiển thị và chọn thanh lệnh đang hiện khi làm mới. Bản sửa xử lý trường hợp lưới Tiếp nhận còn ở tab nền.
- `sep-analyzer/sync_app_sep.ps1` gọi Check SĐT trước khi ghi `sep_android_latest.json` để có thể giữ lại SĐT đã lưu ở snapshot trước. Cả ba script đã được áp dụng vào runtime PC 1.7.5 tại `C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer`.

**Kết quả đã kiểm thử**

| Ca thử | Kết quả |
|---|---|
| `Đồng bộ từ SEP` trên PC đang chạy, cả 39 SO đã lưu số | Mở đúng Tiếp nhận. Log `cache=39, fromIntake=0, pending=0`. Sau đồng bộ vẫn đủ 39 SĐT. |
| Cùng EXE PC 1.7.5 với bản sao có một SO chưa lưu số và 38 SO đã lưu | Đồng bộ với SEP thật. Log `cache=38, fromIntake=1, pending=0`. Đối chiếu trên lưới xác nhận đúng một ô được mở. Số đọc được khớp SO trong cả snapshot lẫn cache. 38 số còn lại giữ nguyên. |

**Khi đóng gói**, kiểm tra bản PC mới chạy cả ba script trên từ thư mục runtime mà EXE sử dụng. EXE nạp các script này từ đĩa, vì vậy cần đưa chúng vào quy trình cài đặt hoặc cập nhật runtime của bản phát hành. `sep_android_latest.json` và `sdt_full_cache.json` là dữ liệu riêng của mỗi máy. Antigravity kiểm tra lại hai ca trên sau khi đóng gói.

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
