# TÀI LIỆU BÀN GIAO DỰ ÁN SANG OPENAI CODEX (`CODEX_HANDOFF.md`)

## Cập nhật PC 1.7.1 ngày 27/12/2026

Theo yêu cầu mới, sản phẩm không phải Apple mặc định Địa chỉ `TP Hồ Chí Minh`. Tài khoản luôn bỏ tích, Mật khẩu chỉ bật với Laptop/MacBook. Ngoại quan giữ mô tả thực tế và bổ sung một lần `Không tiếp nhận dữ liệu và các phụ kiện không liên quan đến máy`. Ngày hẹn trả tính theo cùng lịch nghỉ và giới hạn SLA 7/14 ngày làm việc như màn quản lý PC, loại dịch vụ được xác minh đầu tiên. Gói dịch vụ có chung S/N với máy không được chọn làm sản phẩm. Nếu còn nhiều máy phù hợp thì cần người dùng chọn. Chi tiết và kiểm thử tại `sep-warranty-rust/web/INTAKE-1.7.1.md`. Giữ nguyên nguyên tắc không tự bấm Lưu trên SEP.

- **Thư mục gốc dự án (Git Monorepo):** `C:\Users\ASUS\.gemini\antigravity\scratch\sep-bao-hanh-125lvv`
- **Git Remote:** `https://github.com/tienanhtt/sep-bao-hanh-125lvv.git`
- **Thư mục runtime đang chạy trực tiếp trên máy chủ Windows hiện tại:**
  - `C:\Users\ASUS\.gemini\antigravity\scratch\sep-warranty-pc` (Server PC đang chạy cổng `127.0.0.1:8787`)
  - `C:\Users\ASUS\.gemini\antigravity\scratch\sep-analyzer` (Bộ script PowerShell tự động hóa `SEP.Shell`, Lark Desktop, Chrome UIA)
  - *(Lưu ý quan trọng cho Codex: `server.js` tham chiếu `ANALYZER_DIR = path.resolve(__dirname, '..', 'sep-analyzer')`. Khi chỉnh sửa code trong monorepo `sep-bao-hanh-125lvv`, nếu người dùng vẫn đang chạy instance live ở `..\sep-warranty-pc` và `..\sep-analyzer` ngoài thư mục `scratch`, cần đồng bộ file giữa 2 nơi hoặc chuyển hẳn shortcut sang chạy từ trong `sep-bao-hanh-125lvv`.)*

---

## 1. TỔNG QUAN DỰ ÁN

### 1.1. Tên ứng dụng, mục đích và đối tượng sử dụng
- **Tên ứng dụng:** **SEP Bảo Hành — 125LVV** (Hiển thị trên PC: `SEP Bảo Hành • 125LVV (PC)`, trên Android: `SEP Bảo Hành`).
- **Mục đích:**
  1. Theo dõi, phân loại SLA (ngày làm việc trừ Thứ 7, Chủ nhật, Lễ Tết VN), cảnh báo quá hạn và đồng bộ trạng thái toàn bộ **phiếu tiếp nhận bảo hành (`SO`)** tại cửa hàng **CellphoneS — CPS-HCM-Q09-125LVV** (125 Lê Văn Việt, Quận 9 / TP. Thủ Đức, TP.HCM).
  2. Đối chiếu tự động dữ liệu giữa phần mềm nội bộ **`SEP.Shell.exe`** (`C:\SEP\CPS\HCM\SEP.Shell.exe`), ứng dụng **Lark Desktop** (group `PBH_125LVV_HCM`, `125LVV _ NHẬP CŨ - ĐỔI LỖI`), kiểm tra tồn kho đổi mới (`Tồn kho hiện hành shop` / `Tồn kho hiện hành V2`), và gửi báo cáo ca làm việc qua **Telegram**.
  3. **Tự động hóa Lên phiếu tiếp nhận bảo hành (`Phiếu tiếp nhận`)** trực tiếp trên `SEP.Shell.exe`: Nhân viên nhập SĐT, Số S/N (IMEI), Tên sản phẩm hoặc Số phiếu bán/SO cũ và chốt **Loại dịch vụ** trên giao diện App PC → Hệ thống tự tra cứu lịch sử mua hàng (`Tra cứu khách hàng`), gợi ý gói bảo hành (`BHTC`/`BHMR`/ngày mua), tự động mở tab `Phiếu tiếp nhận` trên `SEP.Shell` và điền sẵn toàn bộ 18 trường chuẩn nghiệp vụ để nhân viên chỉ cần kiểm tra ngoại quan, chụp ảnh/video và bấm **Lưu** thủ công.
  4. Tự động kiểm tra định kỳ **Khóa học Lark** và xác nhận công việc **HaraWorks** thông qua cửa sổ Chrome Bot độc lập ẩn ngoài màn hình.
- **Đối tượng sử dụng:** Nhân viên kỹ thuật / tiếp nhận bảo hành cá nhân tại cửa hàng `CPS-HCM-Q09-125LVV` (mã nhân viên kỹ thuật cố định của chủ dự án: **`S03054`**).

### 1.2. Các nền tảng hỗ trợ
1. **Windows Desktop (Windows 10/11 x64):**
   - Backend + Web UI cục bộ chạy trên Node.js (`http://127.0.0.1:8787`), hiển thị dưới dạng cửa sổ ứng dụng độc lập qua Microsoft Edge / Google Chrome `--app` mode (`SEP_Bao_Hanh_PC.vbs`).
   - Hệ thống tự động hóa desktop điều khiển trực tiếp tiến trình WinForms/DevExpress `SEP.Shell.exe`, `Lark.exe` và `chrome.exe` bằng Windows PowerShell 5.1 + C# P/Invoke (Win32 API, MSAA `oleacc.dll` / `Accessibility.dll`, và UI Automation).
2. **Android (minSdk 26 — Android 8.0 trở lên, targetSdk 35):**
   - Ứng dụng native viết bằng Kotlin + Jetpack Compose + Room Database, tối ưu tần số quét 120Hz LTPO (đặc biệt trên OPPO Find X9 Pro / ColorOS), hỗ trợ xem offline, ghi chú ngoài ca, và gửi lệnh điều khiển PC từ xa qua Firebase Firestore.
3. **Cloud Sync trung gian:**
   - **Firebase Authentication + Cloud Firestore (REST API)** đồng bộ snapshot đơn bảo hành và hàng đợi lệnh điều khiển từ xa (`sync_requests`) giữa PC ở cửa hàng và điện thoại Android.

### 1.3. Mục tiêu và định hướng phát triển
- Giảm tối đa thao tác lặp đi lặp lại trên phần mềm `SEP.Shell` (vốn có nhiều ràng buộc khóa trường dữ liệu của DevExpress) mà **vẫn giữ quyền kiểm soát cuối cùng cho con người** (không tự ý bấm nút `Lưu` phiếu tiếp nhận, bắt buộc xác nhận `Loại dịch vụ` trước khi mở phiếu).
- Hoạt động **100% cục bộ bằng đọc cây giao diện (MSAA / Win32 / UIA)** trên PC mà **không chụp ảnh màn hình, không dùng thị giác máy tính hay gọi LLM tốn token/credit** cho các tác vụ đọc bảng/điền form thường nhật.

---

## 2. CÔNG NGHỆ

### 2.1. Ngôn ngữ, Framework, Thư viện và Phiên bản
- **PC App (`sep-warranty-pc/`):**
  - **Runtime:** Node.js `v26.15.1` (tương thích Node.js 18+ LTS vì chỉ dùng module chuẩn có sẵn: `http`, `https`, `fs`, `path`, `child_process` — **0 npm dependencies**, không cần `package.json` hay `node_modules`).
  - **Frontend:** Vanilla HTML5, CSS3 hiện đại (`color-scheme: dark`, CSS Grid/Flexbox, `:has()`, `:focus-visible`, `field-sizing: content`, `accent-color`), Vanilla ES2022 JavaScript đặt gọn trong `sep-warranty-pc/index.html`.
  - **Launcher:** VBScript (`sep-warranty-pc/SEP_Bao_Hanh_PC.vbs`) tự kiểm tra port `8787`, khởi chạy ngầm `node.exe server.js` và mở cửa sổ `--app=http://127.0.0.1:8787 --window-size=1180,820` bằng Microsoft Edge hoặc Chrome.
- **Bộ tự động hóa Windows (`sep-analyzer/`):**
  - **Shell:** Windows PowerShell `5.1` (`Build 26100`).
  - **Embedded C# (.NET Framework 4.x qua `Add-Type`):**
    - Win32 `user32.dll` / `kernel32.dll`: `EnumWindows`, `EnumChildWindows`, `SendMessage` (`WM_GETTEXT`, `WM_SETTEXT`, `BM_GETCHECK`), `SendInput` (`KEYEVENTF_UNICODE`), `AttachThreadInput`, `SetForegroundWindow`, `SetCursorPos`, `mouse_event`.
    - MSAA `oleacc.dll` + `Accessibility.dll` (`IAccessible`, `AccessibleObjectFromWindow`, `AccessibleChildren`) để đọc/tương tác lưới `DevExpress.XtraGrid`, `SearchLookUpEdit`, `RadioGroup`, `XtraTabControl`, `NavBarControl` của `SEP.Shell.exe`.
    - `.NET UIAutomationClient` + `UIAutomationTypes` cho các script đọc cửa sổ Chromium (`Lark.exe`, `chrome.exe` — Gemini chat lịch tuần, khóa học Lark, HaraWorks).
- **Android App (`sep-warranty-android/`):**
  - **Gradle Wrapper:** `9.1.0` (`sep-warranty-android/gradle/wrapper/gradle-wrapper.properties`)
  - **Android Gradle Plugin (AGP):** `9.0.1` (`sep-warranty-android/gradle/libs.versions.toml`)
  - **Kotlin:** `2.3.20` (JVM Toolchain `17`)
  - **KSP:** `2.3.6`
  - **Jetpack Compose BOM:** `2025.05.00` (Material 3 + `material-icons-extended`)
  - **AndroidX Core KTX:** `1.16.0`, **Lifecycle:** `2.9.0`, **Activity Compose:** `1.10.1`
  - **Room Database:** `2.7.1` (`room-runtime`, `room-ktx`, `room-compiler`, schema version `9` với đầy đủ `Migration` từ `1` → `9`)
  - **Kotlinx Coroutines:** `1.10.2`
  - **Kotlinx Serialization JSON:** `1.8.1`
  - **Unit Test:** `JUnit 4.13.2`, `kotlinx-coroutines-test 1.10.2`

### 2.2. Database, API, Backend, Frontend
- **Cloud Backend:**
  - **Firebase Auth REST API:** `https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword` (xác thực bằng tài khoản đồng bộ riêng `sep.sync.125lvv@cps.local`).
  - **Cloud Firestore REST API (`v1`):**
    - Document `shops/CPS-HCM-Q09-125LVV`: Lưu `updatedAt`, `shiftLabel`, `totalCount`, `ordersJson` (chuỗi JSON tối đa 900.000 bytes).
    - Document `sync_requests/CPS-HCM-Q09-125LVV`: Hàng đợi lệnh điều khiển từ xa giữa Android → PC (`requestedAt`, `mode` thuộc `['SYNC_SEP', 'CHECK_STOCK', 'RUN_WORK_CHECK', 'RUN_COURSES_CHECK']`, `status` thuộc `['PENDING', 'RUNNING', 'DONE', 'ERROR']`, `handledAt`).
  - **Firestore Security Rules:** `sep-warranty-android/firestore.rules` khóa chặt chỉ cho phép email `sep.sync.125lvv@cps.local` đọc/ghi đúng document `CPS-HCM-Q09-125LVV`, chặn xóa (`allow delete: if false`) và kiểm tra schema/kiểu dữ liệu nghiêm ngặt.
- **Local Storage:**
  - **Trên PC:** Các file JSON phẳng trong `sep-analyzer/` và `sep-warranty-pc/` (`sep_android_latest.json`, `pc_notes.json`, `pc_meta.json`, `pc_intake_presets.json`, `weekly_staff_schedule.json`, `stock_request_state.json`, `lark_pbh_cache.json`, `lark_doi_loi_cache.json`, `zalo_state.json`).
  - **Trên Android:** SQLite thông qua Room (`WarrantyDatabase.kt` gồm 3 bảng: `warranty_orders`, `so_local_notes`, `custom_holidays`) + `SharedPreferences` cho thông tin lần đồng bộ cuối.
- **Local HTTP API (`sep-warranty-pc/server.js` trên `http://127.0.0.1:8787`):**
  - `GET /` hoặc `GET /index.html`: Trả giao diện Web PC.
  - `GET /doggo.jpg`: Trả icon ứng dụng.
  - `GET /api/state`: Đọc danh sách đơn `orders`, ghi chú `notes`, thông tin đồng bộ `meta`.
  - `POST /api/notes`: Lưu ghi chú ngoài ca / đánh dấu đã xin hàng (`stock_request_state.json`) cho từng mã `SO`.
  - `POST /api/sync-cloud`: Kéo snapshot đơn bảo hành từ Firestore về PC.
  - `POST /api/sync-sep`: Chạy `sep_refresh_warranty.ps1` + `sync_app_sep.ps1` để quét lưới SEP + Lark và đẩy lên Firestore.
  - `POST /api/check-stock`: Quét SEP kèm cờ `-CheckStock` để kiểm tra tồn kho đổi mới theo đúng `Mã hàng`.
  - `POST /api/run-work-check`: Chạy `run_manual_work_check.ps1` (quét Lark + SEP, đẩy Cloud và gửi 3 tin báo cáo ca qua Telegram).
  - `POST /api/run-courses-check`: Chạy `run_manual_courses_check.ps1` (mở Chrome Bot ẩn ngoài màn hình kiểm tra khóa học Lark + xác nhận 2 bước HaraWorks và báo Telegram).
  - `GET /api/staff-schedule`: Trả về mã nhân viên **Thu ngân** & **Quản lý** đang trực ca hiện tại (Ca sáng `< 15h` vs Ca chiều `>= 15h`) từ `weekly_staff_schedule.json`.
  - `POST /api/sync-staff-schedule`: Chạy `sync_staff_schedule_gemini.ps1 -ForceAskGemini` để đọc bảng lịch tuần mới nhất từ hội thoại Google Gemini `Lịch làm việc cá nhân tuần`.
  - `GET / POST /api/intake-presets`: Đọc/lưu cấu hình mặc định và lịch sử 15 phiếu vừa tra cứu gần nhất (`pc_intake_presets.json`).
  - `POST /api/intake`: Thực thi `sep_intake_helper.ps1` với 3 chế độ `lookup_only` (chỉ tra cứu & gợi ý Loại DV), `lookup_and_fill` (tra cứu + mở tab Phiếu tiếp nhận & điền tự động), hoặc `fill_only` (điền từ dòng hóa đơn khách chọn hoặc bổ sung vào tab đang mở).

### 2.3. Công cụ và Môi trường cần thiết
- Hệ điều hành **Windows 10/11** có phiên desktop tương tác (interactive user session — không khóa màn hình/tắt nguồn khi chạy UI Automation).
- Phần mềm nội bộ **`SEP.Shell.exe`** cài tại `C:\SEP\CPS\HCM\SEP.Shell.exe` (.NET WinForms + DevExpress `v16.x`/`v17.x`).
- **Node.js** (khuyến nghị `>= 18.x`, hiện tại đang dùng `v26.15.1`).
- **Google Chrome** (`C:\Program Files\Google\Chrome\Application\chrome.exe`) và/hoặc **Microsoft Edge** (cho cửa sổ `--app` và profile Chrome Bot `C:\Users\ASUS\AppData\Local\SepBotChromeProfile`).
- **Lark Desktop** (`Lark.exe`) đã đăng nhập tài khoản nhân viên để đọc trực tiếp group bảo hành.
- *(Tùy chọn cho build Android)* **JDK 17** và **Android SDK Platform 35**.
- *(Tùy chọn cho gửi thông báo Telegram)* Script gửi Telegram tại `C:\Users\ASUS\.gemini\antigravity\scratch\telegram-notifier\send_telegram.ps1`.

---

## 3. KIẾN TRÚC MÃ NGUỒN

### 3.1. Cây thư mục và vai trò từng thư mục

```text
sep-bao-hanh-125lvv/                         # Thư mục gốc dự án (Git Monorepo)
├── .gitignore                               # Loại trừ toàn bộ file cấu hình bí mật, cache khách hàng, file build
├── README.md                                # Giới thiệu tổng quan 3 phân hệ và hướng dẫn tạo file config từ mẫu
├── CODEX_HANDOFF.md                         # Tài liệu bàn giao toàn diện sang OpenAI Codex (file này)
│
├── sep-warranty-pc/                         # [PHÂN HỆ 1] Ứng dụng Desktop Windows (Node.js + Vanilla Web UI)
│   ├── server.js                            # HTTP server (127.0.0.1:8787), cầu nối gọi PowerShell, đồng bộ Firestore & polling remote sync 8s/lần
│   ├── index.html                           # Toàn bộ UI/UX 2 tab: "📊 Quản lý đơn SO" & "➕ Lên phiếu tiếp nhận"
│   ├── SEP_Bao_Hanh_PC.vbs                  # Launcher khởi động ngầm server.js và mở cửa sổ Edge/Chrome App Mode
│   ├── weekly_staff_schedule.json           # Lịch ca làm việc trong tuần của 2 Thu ngân & 2 Quản lý trích xuất từ Gemini
│   ├── pc_meta.json                         # Metadata thời điểm đồng bộ gần nhất trên PC
│   ├── pc_intake_presets.json               # Lịch sử tra cứu phiếu tiếp nhận gần đây (runtime)
│   ├── pc_notes.json                        # Ghi chú ngoài ca theo mã SO trên PC (runtime, gitignored)
│   ├── doggo.jpg / doggo.ico                # Icon thương hiệu của app
│
├── sep-analyzer/                            # [PHÂN HỆ 2] Động cơ Tự động hóa Windows (PowerShell + C# Win32/MSAA/UIA)
│   ├── sep_intake_helper.ps1                # [QUAN TRỌNG] Engine C# SepIntakeEngine tra cứu KH & tự điền 18 trường Phiếu tiếp nhận trên SEP.Shell
│   ├── sync_staff_schedule_gemini.ps1       # Đọc lịch làm việc tuần của Thu ngân/Quản lý từ chat Gemini trên Chrome qua UIA
│   ├── sep_refresh_warranty.ps1             # Tự mở/đăng nhập SEP.Shell (nếu đang tắt), mở tab Tiếp nhận, xóa bộ lọc SO/IMEI, lọc 12 tháng & Làm mới
│   ├── sync_app_sep.ps1                     # Đọc lưới Tiếp nhận SEP (MSAA), ghép dữ liệu Lark + Tồn kho, đẩy snapshot lên Firestore
│   ├── analyze_sep.ps1                      # Phân tích SLA/cảnh báo và xuất 3 file báo cáo ca (msg1, msg2, msg3) gửi Telegram
│   ├── check_sep_stock.ps1                  # Tự động mở tab Tồn kho hiện hành shop & V2 trên SEP để tra tồn khả dụng theo đúng Mã hàng
│   ├── read_lark_pbh.ps1                    # Đọc trực tiếp tin nhắn group Lark Desktop ('PBH_125LVV_HCM', '125LVV _ NHẬP CŨ - ĐỔI LỖI') qua UIA
│   ├── run_manual_work_check.ps1            # Pipeline nút "📋 KT Công việc": Lark -> SEP -> Analyze 3 tin -> Sync Cloud -> Gửi Telegram
│   ├── run_chrome_checks_desktop2.ps1       # Mở Chrome Bot profile riêng ở tọa độ âm (-2400, 100) quét Khóa học + xác nhận HaraWorks rồi tự đóng
│   ├── check_courses_chrome.ps1             # Đọc danh sách khóa học Lark từ HWND cửa sổ Chrome Bot
│   ├── check_haraworks_chrome.ps1           # Vào mục 'Chưa xác nhận' trên HaraWorks và bấm đủ 2 bước 'Xác nhận đã hiểu rõ' -> 'Xác nhận'
│   ├── run_manual_courses_check.ps1         # Pipeline nút "🎓 KT Khóa học": chạy run_chrome_checks_desktop2.ps1 và gửi báo cáo Telegram
│   ├── sync_sep_to_firestore.ps1            # Script độc lập đẩy JSON lên Firestore REST API
│   ├── auto_sync_scheduled.ps1              # Script dùng cho Windows Task Scheduler đồng bộ tự động mỗi 30 phút
│   ├── firebase_sync_config.example.json    # Mẫu cấu hình kết nối Firebase Auth & Firestore
│   └── sep_login_config.example.json        # Mẫu cấu hình đường dẫn & tài khoản tự đăng nhập SEP.Shell
│
└── sep-warranty-android/                    # [PHÂN HỆ 3] Ứng dụng Di động Android (Kotlin + Jetpack Compose + Room)
    ├── app/build.gradle.kts                 # Cấu hình build Android, đọc local.properties sinh BuildConfig cho Firebase
    ├── gradle/libs.versions.toml            # Quản lý tập trung phiên bản thư viện (AGP 9.0.1, Kotlin 2.3.20, Room 2.7.1)
    ├── firestore.rules                      # Luật bảo mật Cloud Firestore cho shops/ và sync_requests/
    ├── firebase.json / .firebaserc          # Cấu hình triển khai Firebase Firestore Rules & Indexes
    ├── local.properties.example             # Mẫu cấu hình SDK path & thông tin đồng bộ Firebase cho Android
    └── app/src/
        ├── main/kotlin/com/cps/sepwarranty/
        │   ├── MainActivity.kt              # Entrypoint UI Compose, kích hoạt 120Hz, tìm kiếm, copy mẫu xin hàng, mở Form Lark
        │   ├── domain/
        │   │   ├── BusinessCalendar.kt      # Thuật toán tính ngày làm việc & lịch nghỉ lễ Việt Nam 2025-2028
        │   │   └── WarrantyModels.kt        # Data model đơn SO, đánh giá SLA, phân nhóm biểu đồ & ETA chuyển hàng
        │   ├── data/
        │   │   ├── WarrantyRepository.kt    # Kết hợp Room DB + FirestoreSyncClient + xuất/nhập bản sao lưu JSON
        │   │   ├── local/WarrantyDatabase.kt# Room DB v9 (warranty_orders, so_local_notes, custom_holidays)
        │   │   └── remote/FirestoreSyncClient.kt # Gọi Firebase Auth & Firestore REST API, gửi lệnh remote sync chờ PC phản hồi
        │   └── ui/
        │       ├── WarrantyViewModel.kt     # Quản lý StateFlow bộ lọc, tìm kiếm, đồng bộ thủ công & điều khiển PC từ xa
        │       ├── components/
        │       │   ├── WarrantyBarChart.kt  # Biểu đồ 5 cột tương tác có hiệu ứng thu gọn khi cuộn danh sách
        │       │   ├── WarrantyOrderCard.kt # Thẻ tóm tắt đơn SO kèm thanh tiến độ SLA và nút hành động nhanh
        │       │   ├── OrderDetailSheet.kt  # BottomSheet chi tiết đơn SO, ghi chú ngoài ca, Submit hỏi PBH / Xin hàng
        │       │   └── SettingsSheet.kt     # Cấu hình ngày nghỉ lễ tùy chỉnh, sao lưu/khôi phục JSON, cấu hình Cloud
        │       └── theme/ (Color.kt, Theme.kt) # Bảng màu Soft Dark Mode đồng bộ với bản PC
        └── test/kotlin/com/cps/sepwarranty/domain/
            └── BusinessCalendarTest.kt      # Unit test kiểm thử công thức trừ Thứ 7, CN và ngày lễ Việt Nam
```

### 3.2. Luồng dữ liệu và cách các module liên kết

1. **Luồng Đồng bộ Quản lý Đơn SO (`SEP.Shell` + `Lark` ➔ `PC` ➔ `Firestore` ➔ `Android`):**
   - Khi người dùng bấm **`↻ Đồng bộ từ SEP`** trên PC (hoặc bấm làm mới từ xa trên Android):
   - `server.js` kiểm tra khóa mutex `sepBusy` (tránh 2 tiến trình điều khiển chuột/bàn phím `SEP.Shell` cùng lúc; trả HTTP `409` nếu đang bận).
   - `sep_refresh_warranty.ps1` kích hoạt cửa sổ `SEP.Shell`, mở tab `Tiếp nhận`, xóa sạch ô lọc `Số phiếu`/`IMEI`, đặt khoảng thời gian 12 tháng và bấm `Làm mới`.
   - `sync_app_sep.ps1` gọi `read_lark_pbh.ps1` (nếu cache Lark quá 30 phút và `Lark.exe` đang mở), đọc trực tiếp 20 cột cần thiết từ lưới 90+ cột của `SEP.Shell` qua MSAA (`SepReaderV4`), tùy chọn gọi `check_sep_stock.ps1` nếu có cờ `-CheckStock`, xuất file `sep-analyzer/sep_android_latest.json` và đẩy thẳng lên Firestore `shops/CPS-HCM-Q09-125LVV`.
   - Ứng dụng Android gọi `FirestoreSyncClient` tải `ordersJson`, lưu vào bảng `warranty_orders` trong Room DB (giữ nguyên các ghi chú cá nhân ở bảng `so_local_notes`).

2. **Luồng Điều khiển PC từ xa từ Điện thoại Android (`Android` ➔ `Firestore` ➔ `PC`):**
   - Android ghi trạng thái `status: "PENDING"` cùng `mode` (`SYNC_SEP`, `CHECK_STOCK`, `RUN_WORK_CHECK`, `RUN_COURSES_CHECK`) và `requestedAt` (epoch ms) lên document `sync_requests/CPS-HCM-Q09-125LVV`.
   - Trên PC, `server.js` chạy hàm `pollRemoteSyncRequests()` mỗi **8 giây/lần**. Khi thấy lệnh `PENDING` mới (`requestedAt > lastHandledRemoteAt`) và `sepBusy === false`, PC cập nhật `status: "RUNNING"`, thực thi PowerShell tương ứng, đẩy dữ liệu mới lên `shops/CPS-HCM-Q09-125LVV`, rồi cập nhật `status: "DONE"`. Android đang chờ sẽ tải ngay snapshot mới về máy.

3. **Luồng Tự động Lên phiếu tiếp nhận (`App PC Tab 2` ➔ `server.js` ➔ `sep_intake_helper.ps1` ➔ `SEP.Shell`):**
   - Giao diện `index.html` thu thập thông tin khách/sản phẩm + **`packageName` (`Loại dịch vụ` bắt buộc người dùng chọn/xác nhận)** + `cashier` + `manager` → gửi `POST /api/intake`.
   - `server.js` ghi payload ra file tạm `intake_req_<timestamp>.json`, gọi `sep_intake_helper.ps1`, đọc kết quả từ `intake_out_<timestamp>.json`, lưu lịch sử tra cứu vào `pc_intake_presets.json` và xóa file tạm trong khối `finally`.
   - `sep_intake_helper.ps1` điều khiển `SEP.Shell` qua `SepIntakeEngine` (MSAA + Win32), đọc lại trạng thái thực tế của toàn bộ 18 trường trên form (`sepFormState`), phân loại thành `filledFields` (đã điền xong) và `missingFields` (cần người dùng bổ sung trước khi bấm Lưu) rồi trả về giao diện PC.

### 3.3. Cách quản lý State và Lưu trữ dữ liệu
- **Frontend PC (`index.html`):** Quản lý state hoàn toàn trong bộ nhớ qua 2 object nhẹ `state` (cho tab Quản lý đơn SO: `groupMode`, `selectedBar`, `selectedAlert`, `query`, `selectedSo`, `overviewExpanded`) và `intakeState` (cho tab Lên phiếu tiếp nhận: `busy`, `lastResult`, `history`), render lại DOM qua hàm `render()`, `renderDetail()` và `renderIntakeResult()`. Ghi chú ngoài ca được lưu bền vững xuống `pc_notes.json` qua `POST /api/notes`.
- **Android (`WarrantyViewModel.kt`):** Kiến trúc UDF (Unidirectional Data Flow) chuẩn Jetpack Compose — kết hợp (`combine`) 4 nguồn `Flow` (`repository.observeEvaluatedOrders()`, `repository.observeCustomHolidays()`, `filterFlow`, `metaFlow`) thành một `StateFlow<WarrantyUiState>` duy nhất.

---

## 4. LOGIC NGHIỆP VỤ (QUAN TRỌNG — PHẢI GIỮ CHÍNH XÁC)

### 4.1. Logic Tính Ngày Làm Việc (SLA) & Phân Nhóm Đơn Bảo Hành SO
Áp dụng đồng nhất ở cả 3 nơi: `sep-analyzer/sync_app_sep.ps1`, `sep-warranty-pc/index.html`, và `sep-warranty-android/.../BusinessCalendar.kt`:
- **Ngày làm việc (`bizDays`):** Đếm số ngày từ ngày kế tiếp `Ngày tiếp nhận` đến ngày hiện tại, **trừ Thứ 7, Chủ nhật và danh sách ngày nghỉ lễ theo luật Việt Nam** (Tết Dương lịch, Tết Âm lịch, Giỗ Tổ Hùng Vương 10/3 ÂL, 30/4–1/5, Quốc khánh 2/9 cho các năm `2025–2028`, cộng thêm các ngày lễ tùy chỉnh trên Android).
- **2 Nhóm thời hạn SLA:**
  - **Nhóm SLA Ngắn (`5–7 ngày làm việc`):** Khi `Loại bảo hành` hoặc `Mô tả tiếp nhận` khớp regex `thẩm định | 1 đổi 1 | 1-1 | rv-rn | đổi mới | 5-7 ngày`.
    - Ngưỡng cảnh báo sắp hạn (`slaWarn`): **`5`** ngày LV.
    - Hạn tối đa (`slaMax`): **`7`** ngày LV.
    - Ngưỡng thiếu thông tin cần Submit hỏi PBH (`missThr`): **`> 5`** ngày LV.
  - **Nhóm SLA Tiêu chuẩn (`7–14 ngày làm việc`):** Các loại còn lại (`Bảo hành hãng`, `Sửa chữa dịch vụ`, `Bảo hành`, `Bảo hành dịch vụ`, v.v.).
    - Ngưỡng cảnh báo sắp hạn (`slaWarn`): **`11`** ngày LV.
    - Hạn tối đa (`slaMax`): **`14`** ngày LV.
    - Ngưỡng thiếu thông tin cần Submit hỏi PBH (`missThr`): **`> 7`** ngày LV.
- **5 Cột Trạng Thái Biểu Đồ (`ChartBucket`):**
  1. `JUST_RECEIVED` (*Tiếp nhận* — Đỏ `#EF4444`): `trang_thai === "Đang tiếp nhận"` và chưa vi phạm cảnh báo/quá hạn.
  2. `IN_PROGRESS` (*Đang TTBH* — Vàng `#CA8A04`): Đang xử lý tại PBH/TTBH trong hạn an toàn.
  3. `WARNING` (*Sắp hạn* — Cam `#F97316`): Thuộc 3 trạng thái đang xử lý (`Đang tiếp nhận`, `Đang sửa`, `Đang điều phối`) và `bizDays >= slaWarn` hoặc còn `<= 2` ngày lịch tới ngày hẹn khách.
  4. `OVERDUE` (*Quá hạn* — Đỏ đậm `#B91C1C`): Đã quá ngày hẹn khách (`calToDue < 0`) hoặc `bizDays > slaMax`.
  5. `READY_RETURN` (*Chờ trả* — Xanh lá `#16A34A`, riêng đơn **Đổi mới tại Shop** hiển thị Xanh dương `#0284C7`): Máy đang trên đường từ PBH chuyển về Shop (`Phòng bảo hành CellphoneS:Đ.phối -> CPS-HCM-Q09-125LVV:T.tân`) hoặc `Hoàn thành` nhưng ô `Đã trả khách` chưa tích.
- **Điều kiện tự bật/tắt nút `Submit hỏi PBH`:**
  - Chỉ bật khi đơn đang xử lý, không nằm tại Shop, không đang trên đường trả về Shop, `bizDays > missThr`, và **chưa có thông tin lỗi/sửa chữa thực chất** cả trên cột `Kết quả sửa` của SEP lẫn trên group Lark `PBH_125LVV_HCM` (hàm `hasFaultOrRepairInfo` tự loại bỏ các chuỗi rỗng/ghi chú chuyển kho chung chung như `"."`, `"gửi hãng"`, `"gửi TTBH"`, `"gửi Cares"`, ngày tháng đơn thuần).
  - Khi bấm: Tự copy mã `SO`, đánh dấu thời gian đã submit và mở Form Lark (`https://dieuphuc.sg.larksuite.com/share/base/form/shrlgkk3ydH9NmkBPfgHdp4MSFb`).
- **Logic Đơn `Shop đổi mới cho khách` & Nút `Xin hàng`:**
  - Nhận diện qua regex trên tổ hợp (`ket_qua_sua` + `ghi_chu_pbh` + `lark_note`): `shop (test lại đúng lỗi)? đổi mới | đổi mới (cho khách|tại shop) | thông tin đổi lỗi từ pbh | chờ đổi lỗi | yêu cầu shop đổi`.
  - Khi check tồn kho (`check_sep_stock.ps1`), tra theo đúng cột **`Mã hàng`** (index `20` trên lưới Tiếp nhận) trên `Tồn kho hiện hành shop` (tại `125LVV`) và `Tồn kho hiện hành V2` (các shop khác).
  - Tính ETA chuyển hàng tự động (`getStockEtaInfo` / `computeStockEta`):
    - Shop khu vực Quận 9 / Thủ Đức (`241DXH`, `18VVN`, `59QT`, `*LVV`, `*DXH`, `*VVN`, `*KVC`, `*Q9`, `*Q2`, `*TD`...) → **`0` ngày (`Trong ngày (Q9/Thủ Đức)`)**.
    - Nội thành TP.HCM (`HCM.*`) → **`3` ngày (`~3 ngày (Nội thành HCM)`)**.
    - Shop tỉnh → **`5` ngày (`~5 ngày (Shop tỉnh)`)**.
  - Bấm `Xin hàng`: Copy mẫu 4 dòng chuẩn (`Số SO`, `Tên hàng`, `Lý do xin: <tóm tắt lỗi đã cắt bỏ câu hẹn> + PBH báo shop đổi mới`, `3 kho gần nhất có hàng`), lưu vào `stock_request_state.json`. Khi đợt đồng bộ sau phát hiện `stock_status === "IN_SHOP"`, hệ thống tự chuyển nút sang màu xanh lá **`✓ Đã có hàng tại Shop`** và bắn thông báo Telegram.

---

### 4.2. Logic Nghiệp Vụ Tự Động Lên Phiếu Tiếp Nhận (`sep_intake_helper.ps1` + `index.html`)

> **CẢNH BÁO KỸ THUẬT CỰC KỲ QUAN TRỌNG (ĐÃ XÁC MINH TỪ MÃ IL CỦA `SEP.Care.Client.dll`):**
> Trong class `View_TiepNhan` của phần mềm `SEP.Shell`:
> 1. Khi người dùng chọn hóa đơn trong popup `Chọn phiếu bán / phiếu sửa`, SEP gán `_isCustomerCompany = true` và gọi `buildCarePackage(false)` làm rỗng `DataSource` của ô `Loại dịch vụ` (`cboPackageId` còn `0` dòng), **khóa cứng không cho chọn hay sửa lại `Loại dịch vụ` nữa** (nhưng vẫn giữ nguyên `EditValue` số nguyên đã chọn ở Bước 1 để validate với `_localPackage` khi Lưu).
> 2. Ngược lại, nếu đổi `cboPackageId` muộn sau khi đã điền thông tin khách, sự kiện `cboPackageId_EditValueChanged` sẽ đổi `cboContact` (`Đối tượng`) và ghi đè làm mất thông tin khách hàng.
> 3. Sự kiện `CboErrorId_EditValueChanged` (ô `Lỗi dự kiến`) tự động nối thêm chuỗi `"- <Tên lỗi>"` vào ô `Mô tả lỗi` (`txtDescription`).

Vì vậy, **THỨ TỰ 9 BƯỚC THAO TÁC TRÊN `Phiếu tiếp nhận` PHẢI GIỮ NGUYÊN TUYỆT ĐỐI NHƯ SAU**:

1. **Bước 0 — Tra cứu thông tin & Gợi ý `Loại dịch vụ` (trước khi mở phiếu hoặc trong `lookup_and_fill`):**
   - Kiểm tra cache đơn SO cũ (`sep_android_latest.json`): Nếu người dùng chỉ đưa mã `SO.xxx`, tự động rút SĐT, S/N và Tên sản phẩm từ phiếu SO cũ.
   - Mở tab **`Tra cứu khách hàng`** trên `SEP.Shell`, xóa ô tìm kiếm con bên trên lưới (nếu có chữ lọc cũ), điền `Số điện thoại` / `IMEI`, bấm `Tra cứu`.
   - **Tra cứu chéo thông minh khi người mang máy đi bảo hành khác SĐT người mua:** Nếu tra theo SĐT khách đưa mà không thấy hóa đơn khớp với S/N, hệ thống tự tra tiếp lần 2 theo riêng `IMEI/S/N`. Nếu tìm thấy máy đó được mua bằng SĐT khác (`buyerPhone`), hệ thống tự động:
     - Dùng `buyerPhone` điền vào ô **`Điện thoại`** để SEP lấy đúng tên chủ hóa đơn và liên kết được phiếu bán.
     - Đưa SĐT người mang máy tới vào ô **`Số liên hệ`** (`otherTelEdit`) và hiện cảnh báo màu vàng rõ ràng trên App PC.
   - **Quy tắc tính điểm khớp hóa đơn (`Score-Purchases`):**
     - Khớp chính xác S/N / IMEI: `+1000` điểm (khớp một phần: `+650`).
     - Khớp chính xác Số phiếu bán: `+950` điểm (khớp một phần: `+550`).
     - Khớp từng từ khóa Tên sản phẩm: `+90` điểm/từ (khớp đủ mọi từ khóa: thưởng thêm `+320`).
     - Ưu tiên đơn mua gần nhất: cộng tối đa `+40` điểm giảm dần theo số tháng.
   - **Quy tắc gợi ý `Loại dịch vụ` (`Resolve-ServicePackage`) khớp chính xác 8 mục của SEP (`Bảo hành`, `Sửa chữa dịch vụ`, `Bảo hành hãng`, `Bảo hành 1 đổi 1`, `Bảo hành RV-RN`, `Bảo hành dịch vụ`, `Bảo hành RV-RN (chưa rơi)`, `Thẩm định`):**
     1. Sản phẩm còn bảo hành và **mua dưới 30 ngày** tính từ ngày xuất hóa đơn (`0 <= daysSinceBuy < 30`) ➔ **`Thẩm định`**.
     2. Sản phẩm có gói BHMR còn hạn thuộc nhóm **`1 đổi 1` / `VIP`** ➔ **`Bảo hành 1 đổi 1`**.
     3. Sản phẩm có gói BHMR còn hạn thuộc nhóm **`Rơi vỡ / Rơi nước (RV-RN)`** ➔ Mặc định gợi ý **`Bảo hành RV-RN (chưa rơi)`** *(người dùng chủ động tích sang `Bảo hành RV-RN` trên khung chọn riêng nếu máy thực tế đã bị rơi vỡ/vào nước)*.
     4. Sản phẩm còn hạn tại cột **`BHTC`** (`BHTC >= hôm nay`) ➔ **`Bảo hành hãng`**.
     5. Sản phẩm quá thời hạn tại cột **`BHTC`** (`BHTC < hôm nay` hoặc hết BH) ➔ **`Sửa chữa dịch vụ`**.

2. **Bước 1 (BẮT BUỘC ĐẦU TIÊN KHI VỪA MỞ TAB `Phiếu tiếp nhận`) — Tích chọn `Loại dịch vụ` (`cboPackageId`):**
   - Trên giao diện App PC, người dùng **bắt buộc phải tích chọn 1 trong 8 thẻ `Loại dịch vụ`** ở khung riêng `⭐ 2. Chọn Loại dịch vụ bảo hành` (nếu chưa chọn, App chặn ngay không cho mở SEP).
   - Ngay khi bấm `Thêm` mở tab `Phiếu tiếp nhận` mới (đợi ô `Lễ tân` nạp xong tên nhân viên), script thực hiện chọn ngay `Loại dịch vụ` đã chốt (tối đa 3 lần thử + kiểm tra lại `GetOnlyAccValue`), **trước khi chạm vào ô Điện thoại hay bất kỳ ô nào khác, và tuyệt đối không chạm lại ô `Loại dịch vụ` ở các bước sau**.

3. **Bước 2 — Điền `Điện thoại`, `Số liên hệ`, `Họ và tên` và Quy tắc `Email` lần 1:**
   - Điền `Điện thoại` + nhấn `TAB` để SEP tự gọi Smember nạp `Họ và tên`, `Email`, `Địa chỉ`. Tự đóng hộp thoại thông báo nhỏ nếu SEP bật popup.
   - Điền `Số liên hệ`.
   - Áp dụng **Quy tắc `Email`** trước khi mở hóa đơn (vì sau khi gắn hóa đơn, SEP có thể khóa `ReadOnly` ô Email):
     - **Thiết bị Apple** (`Test-IsAppleProduct`: `apple, iphone, ipad, macbook, imac, mac mini, mac studio, mac pro, airpods, earpods, airtag, apple watch, pencil, magic mouse/keyboard/trackpad, beats`): **Bỏ trống ô Email** (và xóa luôn nếu SEP tự điền email giả `@cps.mail.com` hoặc `null@gmail.com`) để nhân viên tự hỏi và điền email chính xác của khách theo yêu cầu bắt buộc của Apple.
     - **Thiết bị không phải Apple**: Nếu không có thông tin email thì mặc định điền **`null@gmail.com`**.

4. **Bước 3 — Liên kết Hóa đơn bán qua popup `Chọn phiếu bán / phiếu sửa` (và fallback tìm Vật tư):**
   - Bấm nút `...` ở cạnh phải ô `Số phiếu bán`.
   - **Giới hạn khoảng ngày của SEP (`ValidateDateRange`):** Popup `Chọn phiếu bán` của SEP chỉ cho phép khoảng cách giữa `Từ ngày` và `Đến ngày` **tối đa 24 tháng**. Script tự tính cửa sổ an toàn **22–23 tháng** bao quanh ngày mua thực tế của hóa đơn (`SetDatePicker`), điền `SĐT` + `Số phiếu` (hoặc `IMEI`), bấm `Làm mới`, chấm điểm chọn đúng dòng sản phẩm và bấm `OK`.
   - Nếu sau khi gắn hóa đơn mà ô `IMEI`/`Serial` vẫn trống: Tự tích checkbox `IMEI` (nếu chuỗi 15 chữ số) hoặc `Serial` (nếu chuỗi chữ-số) và điền S/N vào.
   - Nếu khách mua ngoài không có hóa đơn trên SEP (`Tên hàng` trống): Tự gõ tên sản phẩm và mở popup `Tìm vật tư` để chọn dòng khớp đầu tiên.
   - Đánh giá lại cờ `isAppleDevice` và `isLaptopDevice` theo đúng tên hàng thực tế SEP vừa nạp, chạy lại `Apply-EmailRule`.

5. **Bước 4 — Quy tắc Checkbox `Tài khoản` và `Mật khẩu`:**
   - Ô **`Tài khoản`** (`chkAcc`): **Mặc định luôn BỎ TÍCH** (trừ khi truyền tài khoản cụ thể).
   - Ô **`Mật khẩu`** (`chkPass`):
     - Nếu sản phẩm **KHÔNG phải là Laptop/MacBook** (`!isLaptopDevice` và không truyền mật khẩu): **Tự động BỎ TÍCH** ô `Mật khẩu`.
     - Nếu sản phẩm **LÀ Laptop hoặc MacBook** (`Test-IsLaptopProduct`: `laptop, macbook, notebook, ultrabook, vivobook, zenbook, thinkpad, ideapad, legion, loq, yoga, inspiron, vostro, xps, latitude, alienware, pavilion, victus, envy, probook, elitebook, omen, katana, cyborg, prestige, modern 14/15, nitro, aspire, predator, swift, tuf gaming, rog strix/zephyrus/flow, lg gram, surface laptop`): **GIỮ TÍCH** ô `Mật khẩu` (và điền mật khẩu nếu người dùng đã nhập trên App, hoặc nhắc trong danh sách cần bổ sung).

6. **Bước 5 — Tự động tích `Lỗi dự kiến` (`cboErrorId`) gần giống nhất với mô tả lỗi:**
   - Hàm `Resolve-ExpectedError` ánh xạ tiếng Việt không dấu từ mô tả lỗi + loại sản phẩm (ví dụ phân biệt tai nghe bị rè/mất tiếng 1 bên ➔ `Lỗi tai nghe` thay vì `Lỗi loa`) vào **đúng 1 trong 42 mã lỗi chuẩn trong CSDL của SEP** *(lưu ý giữ nguyên lỗi chính tả gốc trong DB của SEP là `'Lỗi wìifi/ bluetooth'` — có chữ `ìi` — để khớp 100% khi chọn `SearchLookUpEdit`)*.
   - **Phải chạy Bước 5 TRƯỚC Bước 6** để câu mô tả lỗi ở Bước 6 ghi đè sạch chuỗi `"- <Lỗi>"` do SEP tự chèn.

7. **Bước 6 — Điền `Mô tả lỗi` kèm Câu hẹn chuẩn theo `Loại dịch vụ`, và `Ngoại quan`:**
   - Nếu `Loại dịch vụ` thuộc nhóm **`Thẩm định`**, **`Bảo hành 1 đổi 1`**, hoặc **`Bảo hành RV-RN (chưa rơi)`** ➔ Mặc định ghép câu hẹn:
     > `"Nhận gửi trung tâm bảo hành kiểm tra thẩm định lỗi thời gian từ 5-7 ngày làm việc không bao gồm thứ 7, chủ nhật và các ngày nghĩ lễ được qui định bởi luật"`
   - Nếu `Loại dịch vụ` thuộc nhóm **`Bảo hành`**, **`Sửa chữa dịch vụ`**, **`Bảo hành hãng`**, **`Bảo hành RV-RN`**, **`Bảo hành dịch vụ`** ➔ Mặc định ghép câu hẹn:
     > `"Nhận gửi trung tâm bảo hành kiểm tra thẩm định lỗi thời gian từ 7 - 14 ngày làm việc không bao gồm thứ 7, chủ nhật và các ngày nghĩ lễ được qui định bởi luật"`
   - *(Lưu ý: Giữ nguyên chính xác từng chữ câu hẹn người dùng đã quy định ở trên.)* Nếu người dùng có nhập biểu hiện lỗi (VD: `"Máy sạc không vào điện"`), ghép thành: `"<Biểu hiện lỗi>. <Câu hẹn>"`. Nếu người dùng để trống mô tả lỗi, vẫn điền sẵn `<Câu hẹn>` vào ô `Mô tả lỗi` để nhân viên chỉ cần gõ thêm biểu hiện lỗi lên đầu.

8. **Bước 7 — Điền `Chuyển sang` và Bộ phận nhận:**
   - Ô `Chuyển sang` (`cboToBranchId`): Luôn chọn **`CPSPBH`** (*Phòng bảo hành CellphoneS*).
   - Radio bộ phận nhận (`rndMoveToId`): Luôn tích vào **`Điều phối`**.

9. **Bước 8 — Điền Nhân sự (`Kiểm tra`, `Thu ngân`, `Quản lý`):**
   - **`Kiểm tra`** (`cboReceiptTechnicalId`): Cố định mã nhân viên **`S03054`** (đã lược bỏ ô nhập NV Kiểm tra khỏi giao diện App theo yêu cầu người dùng).
   - **`Thu ngân`** (`cboCashier`) & **`Quản lý`** (`cboManage`):
     - 2 Thu ngân cố định của shop: **`Ngô Việc Liên - S11879`** và **`Trình Thị Mỹ Duyên - S05518`**.
     - 2 Quản lý cố định của shop: **`Lê Văn Tuấn - S10364`** và **`Quách Lê Anh Thi - S01552`**.
     - Tự động chọn theo ca trực thực tế trong ngày (`< 15:00` là Ca sáng `8-15` / `FULL`, `>= 15:00` là Ca chiều `15-22` / `FULL`, trừ người `OFF`/`NGHỈ`/`PHÉP`) đọc từ `weekly_staff_schedule.json` (đồng bộ từ đoạn chat Google Gemini **`Lịch làm việc cá nhân tuần`** tại `https://gemini.google.com/app/cffdd3c4d37f3f67`). Người dùng vẫn có thể bấm đổi nhanh bằng nút radio trên App trước khi lên phiếu.

10. **Bước 9 — Đọc kiểm chứng (`Read-back Verification`) & KHÔNG BẤM LƯU:**
    - Đọc ngược lại giá trị thực tế đang hiển thị trên tất cả 18 control của `SEP.Shell`, lập danh sách xanh (**Đã tự điền**) và danh sách vàng (**Cần bổ sung trước khi Lưu**, luôn bao gồm mục *"Đính kèm hình ảnh / video tiếp nhận trước khi bấm Lưu"*).
    - **Tuyệt đối KHÔNG tự động bấm nút `Lưu` (`CommandSave`)** trên `SEP.Shell`.

---

## 5. GIAO DIỆN UI/UX

### 5.1. Danh sách màn hình & Luồng điều hướng

#### A. Ứng dụng PC (`sep-warranty-pc/index.html`)
Giao diện Desktop 1 cửa sổ không thanh địa chỉ (`1180x820`), gồm **Header cố định** trên cùng và **2 Tab chế độ làm việc chính** chuyển đổi tức thì trên thanh điều hướng (`nav-tabs`):
1. **Header chung:**
   - Logo `doggo.jpg`, tiêu đề `SEP Bảo Hành • 125LVV (PC)`, dòng trạng thái đồng bộ (`#syncMeta`).
   - Cụm chuyển tab: **`📊 Quản lý đơn SO`** | **`➕ Lên phiếu tiếp nhận`**.
   - Cụm 5 nút tác vụ nhanh bên phải:
     - `📋 KT Công việc` (Xanh ngọc)
     - `🎓 KT Khóa học` (Tím nhạt)
     - `📦 Check tồn kho` (Xanh lam)
     - `☁ Tải từ Cloud`
     - `↻ Đồng bộ từ SEP` (Nút chính màu xanh `#2563EB`)
2. **Màn hình Tab 1 — `📊 Quản lý đơn SO` (Bố cục chia 2 cột `1.15fr : 0.85fr`):**
   - **Cột trái:**
     - Khung **Tổng quan 5 cột biểu đồ tương tác** (chuyển đổi giữa 2 chế độ xem: `Trạng thái` 5 cột vs `Loại BH` 4 cột) + 3 chip cảnh báo nhanh (`Tồn ≥3N`, `Hỏi PBH`, `Zalo`). Tự động thu gọn mượt (`apple-spring`) thành thanh mỏng `compact-bar` khi cuộn danh sách xuống và tự bung lại khi cuộn lên đỉnh.
     - Ô tìm kiếm đa năng (tìm theo mã SO, S/N, SĐT, tên khách, tên SP, loại BH, ghi chú cá nhân).
     - Danh sách thẻ đơn `SO` có vạch màu trạng thái bên trái, thanh tiến độ SLA, tag tồn kho đổi mới và nút hành động nhanh (`Submit hỏi PBH` hoặc `Xin hàng`).
   - **Cột phải (Chi tiết đơn SO):**
     - Hiển thị đầy đủ thông tin đơn đang chọn, nút `📋 Copy S/N`, nút **`➕ Lên phiếu mới`** (bấm 1 chạm tự chuyển sang Tab 2 và điền sẵn SĐT, S/N, Tên SP, Mã SO cũ vào form tiếp nhận!), nút `Submit hỏi PBH` / `Xin hàng`, và khu vực **Đánh dấu & Ghi chú ngoài ca** (`Ưu tiên ca tới`, `Cần hỏi PBH`, `Nhắn Zalo vào ca` + ô ghi chú tự do).
3. **Màn hình Tab 2 — `➕ Lên phiếu tiếp nhận` (Bố cục chia 2 cột `1.05fr : 0.95fr`):**
   - **Cột trái (Form nhập tinh gọn gồm 4 `fieldset`):**
     - **`1. Dán nhanh hoặc nhập thông tin tra cứu`**: Ô dán nhanh 1 dòng (tự tách SĐT 10 số, IMEI 15 số / Serial chữ-số, Mã phiếu `SO./BH./SP./XH....`, và Tên sản phẩm) + 4 ô chuẩn (`Số điện thoại khách`, `Số S/N hoặc IMEI`, `Tên hoặc Mã sản phẩm`, `Số phiếu bán / Số SO cũ`).
     - **`⭐ 2. Chọn Loại dịch vụ bảo hành (Bắt buộc — SEP tích ĐẦU TIÊN khi mở phiếu)`**: Khung nổi bật viền xanh-vàng hiển thị banner gợi ý từ SEP và **lưới 8 thẻ radio (`pkg-card`)** kèm mô tả điều kiện & thời gian hẹn (`5–7N LV` vs `7–14N LV`). Thẻ được SEP gợi ý sẽ sáng viền xanh lá (`suggested`), thẻ người dùng chọn sáng nền xanh dương.
     - **`3. Mô tả lỗi & Ngoại quan`**: 2 ô `textarea` tự giãn chiều cao theo nội dung (`field-sizing: content`) kèm hàng chip bấm nhanh các lỗi phổ biến (`Sạc không vào`, `Hao pin / nóng`, `Sọc / đốm màn`, `Loa rè / mất âm`, `Mất nguồn`, `Lỗi Wifi / Bluetooth`) và ngoại quan (`Trầy xước nhẹ`, `Trầy màn & viền`, `Máy đẹp, ko cấn móp`, `Trầy nhiều / cấn nhẹ`). Phần `Mật khẩu màn hình Laptop / MacBook` được thu gọn trong `<details>` để đỡ rối mắt.
     - **`4. Thu ngân & Quản lý ca trực`**: Hiển thị trạng thái ca trực hôm nay, nút `📅 Cập nhật ca từ Gemini`, 2 nút radio chọn Thu ngân (`Ngô Việc Liên - S11879`, `Trình Thị Mỹ Duyên - S05518`) và 2 nút radio chọn Quản lý (`Lê Văn Tuấn - S10364`, `Quách Lê Anh Thi - S01552`), cùng dòng tóm tắt các quy tắc cố định (`Kiểm tra S03054 • Chuyển sang CPSPBH (Điều phối)...`).
     - **Thanh nút hành động cố định dưới đáy cột trái:**
       1. `🔍 1. Check TT & Gợi ý Loại DV` (`lookup_only`)
       2. `⚡ 2. Mở SEP & Điền Phiếu (Theo Loại DV đã chọn)` (`lookup_and_fill`)
       3. `↻ Bổ sung vào phiếu đang mở` (`fill_only` với `reuseOpenForm: true`)
   - **Cột phải (Kết quả tra cứu & Checklist đối chiếu):**
     - Khi chưa tra cứu: Hiển thị hướng dẫn ngắn và danh sách **Phiếu vừa tra cứu gần đây** (bấm để nạp lại 1 chạm).
     - Sau khi chạy: Hiển thị hộp xanh **`✅ Đã tự điền lên tab "Phiếu tiếp nhận" SEP`**, hộp vàng **`✍️ Cần bạn bổ sung / kiểm tra trên SEP trước khi bấm Lưu`**, hộp tím **`🔁 Lịch sử phiếu bảo hành SO từng tiếp nhận`**, hộp thông tin **Khách hàng Smember & Hóa đơn khớp** (kèm tag `BHTC`, `BHMR`, `Gói BHMR`), và danh sách **Toàn bộ lịch sử mua hàng của khách** (mỗi dòng có nút `⚡ Điền máy này lên SEP` để chọn sang máy khác nếu khách mua nhiều máy).

#### B. Ứng dụng Android (`sep-warranty-android/`)
- Màn hình chính 1 cột tối ưu thao tác 1 tay: `TopAppBar` (nút Làm mới từ Cloud / Gửi lệnh điều khiển PC từ xa, nút Cài đặt) → Biểu đồ 5 cột tương tác tự thu gọn khi cuộn → Thanh tìm kiếm → `LazyColumn` thẻ đơn `WarrantyOrderCard`.
- Chạm vào thẻ đơn mở `OrderDetailSheet` (ModalBottomSheet) xem chi tiết, copy S/N, bấm `Submit hỏi PBH` / `Xin hàng`, lưu ghi chú ngoài ca.
- Chạm biểu tượng bánh răng mở `SettingsSheet` quản lý ngày nghỉ lễ tùy chỉnh, xuất/nhập file sao lưu JSON và cấu hình tài khoản đồng bộ Firebase.

### 5.2. Màu sắc, Font chữ, Icon và Quy chuẩn thiết kế
- **Bảng màu Soft Dark Mode thống nhất PC & Android:**
  - Nền chính (`--bg`): `#141B29` (PC) / `#0B1120` (Android)
  - Bề mặt thẻ (`--surface` / `CardDark`): `#1E293B` (hover: `#243247`)
  - Chữ chính (`--text`): `#F8FAFC`, chữ phụ (`--sub`): `#CBD5E1`, chữ mờ (`--muted`): `#94A3B8`
  - Màu trạng thái 5 bước: Đỏ tiếp nhận `#EF4444` → Vàng đang xử lý `#CA8A04` → Cam sắp hạn `#F97316` → Đỏ đậm quá hạn `#B91C1C` → Xanh lá chờ trả `#16A34A` (Xanh dương đổi mới tại shop `#0284C7`).
- **Typography:** `'Segoe UI', system-ui, -apple-system, sans-serif` cho văn bản; `Consolas, monospace` cho các mã định danh (`Mã SO`, `IMEI/S/N`, `Số phiếu bán`).
- **Chuyển động & Tương tác:** Hiệu ứng đàn hồi kiểu iOS/macOS (`cubic-bezier(0.22, 1, 0.36, 1)`, nhấn thu nhỏ nhẹ `scale(0.965)`), hỗ trợ bàn phím và bộ gõ tiếng Việt IME (`!e.isComposing` khi bắt phím `Enter`), trạng thái `:focus-visible` rõ ràng, responsive tự chuyển sang 1 cột dưới `960px` / `640px`.

### 5.3. Những yêu cầu giao diện người dùng đã chốt (KHÔNG ĐƯỢC TỰ Ý ĐỔI LẠI)
1. **Lược bỏ các ô đã có quy tắc cố định** trên form Lên phiếu tiếp nhận để giao diện thật gọn: Đã bỏ ô nhập `NV Kiểm tra` (vì cố định `S03054`), bỏ ô chọn `Chuyển sang` / `Bộ phận nhận` (vì cố định `CPSPBH` -> `Điều phối`), bỏ ô nhập `Email` và `Tài khoản`.
2. **`Loại dịch vụ` phải nằm ở một khung riêng nổi bật trên form chính** (không được giấu vào mục nâng cao thu gọn) để người dùng chủ động tích chọn chắc chắn trước khi mở phiếu tiếp nhận.
3. **`Thu ngân` và `Quản lý` hiển thị sẵn bằng nút chọn trước (radio pills)** với đúng 2 Thu ngân (`S11879`, `S05518`) và 2 Quản lý (`S10364`, `S01552`) của shop, tự động tích sẵn người đang trực ca theo lịch tuần.
4. **Trên Android:** Chỉ làm mới khi người dùng bấm nút thủ công — **không tự động đồng bộ ngầm khi vừa mở app hoặc khi `onResume`**.

---

## 6. TIẾN ĐỘ HIỆN TẠI

### 6.1. Chức năng đã hoàn thành (100% hoạt động thực tế)
- [x] **App Android (`v1.6.0`, Room DB v9):** Biểu đồ 5 cột tương tác, tính SLA trừ T7/CN/Lễ VN, tìm kiếm tức thì, ghi chú ngoài ca, nút `Submit hỏi PBH`, luồng `Xin hàng → Đã xin hàng → Đã có hàng`, sao lưu/khôi phục JSON, điều khiển PC từ xa qua Firestore (`SYNC_SEP`, `CHECK_STOCK`, `RUN_WORK_CHECK`, `RUN_COURSES_CHECK`).
- [x] **App PC — Tab 1 (`📊 Quản lý đơn SO`):** Đồng bộ trực tiếp lưới `SEP.Shell` + `Lark Desktop`, check tồn kho đổi mới theo `Mã hàng`, đẩy/kéo dữ liệu Firestore, lắng nghe lệnh từ điện thoại mỗi 8 giây, chạy kiểm tra công việc & khóa học/HaraWorks báo về Telegram.
- [x] **App PC — Tab 2 (`➕ Lên phiếu tiếp nhận`):**
  - Ô dán nhanh tự bóc tách SĐT + S/N + Mã phiếu + Tên SP; nút `➕ Lên phiếu mới` chuyển thẳng từ đơn SO cũ sang form tiếp nhận.
  - Khung riêng **`⭐ 2. Chọn Loại dịch vụ bảo hành`** với 8 thẻ khớp danh mục SEP, chặn mở phiếu nếu chưa chọn, có nút **`🔍 1. Check TT & Gợi ý Loại DV`** xem hạn `BHTC`/`BHMR` trước khi mở SEP.
  - Tự động hóa trọn vẹn 18/18 trường trên tab `Phiếu tiếp nhận` của `SEP.Shell` theo đúng thứ tự bắt buộc (`Loại dịch vụ` làm thao tác đầu tiên ở Bước 1).
  - Xử lý tra cứu chéo SĐT người mua khác SĐT người mang máy đi bảo hành.
  - Quy tắc Email (Apple để trống / xóa mail giả; hãng khác mặc định `null@gmail.com`), Tài khoản (bỏ tích), Mật khẩu (chỉ giữ tích với Laptop/MacBook), Lỗi dự kiến (tự khớp 42 mã lỗi SEP), Mô tả lỗi + Câu hẹn chuẩn (`5-7 ngày` vs `7 - 14 ngày`), Chuyển sang `CPSPBH` -> `Điều phối`, Kiểm tra `S03054`.
  - Đồng bộ lịch làm việc tuần của 2 Thu ngân & 2 Quản lý từ đoạn chat Google Gemini `Lịch làm việc cá nhân tuần` (`sync_staff_schedule_gemini.ps1`) và tự đặt nhân sự theo ca sáng/chiều.

### 6.2. Chức năng đang làm dở
- Không có tính năng nào bị bỏ dở. Toàn bộ các yêu cầu đến thời điểm bàn giao đã được kiểm thử cú pháp, kiểm thử chạy thật trên `SEP.Shell` và đồng bộ sang thư mục monorepo `sep-bao-hanh-125lvv`.

### 6.3. Chức năng chưa triển khai (Ý tưởng mở rộng tiềm năng)
- Chưa có chức năng lên phiếu tiếp nhận từ xa từ ứng dụng Android (hiện tại tính năng `Lên phiếu tiếp nhận` chỉ thực hiện trực tiếp trên App PC vì nhân viên cần đứng tại quầy nhận máy vật lý, chụp ảnh ngoại quan và bấm `Lưu` trên PC).
- Chưa tự động đính kèm file ảnh/video ngoại quan vào phiếu tiếp nhận trên `SEP.Shell` (nhân viên tự đính kèm trước khi bấm `Lưu`).
- File `git status` trong `sep-bao-hanh-125lvv` hiện đang có các thay đổi mới nhất (`sep-warranty-pc/index.html`, `sep-warranty-pc/server.js`, `sep-warranty-pc/weekly_staff_schedule.json`, `sep-analyzer/sep_intake_helper.ps1`, `sep-analyzer/sync_staff_schedule_gemini.ps1`) **chưa commit / push lên GitHub** (để người dùng chủ động kiểm tra và quyết định commit).

### 6.4. Công việc cuối cùng vừa thực hiện trước khi bàn giao
1. Thiết kế lại khung riêng **`⭐ 2. Chọn Loại dịch vụ bảo hành`** trên `sep-warranty-pc/index.html` và bổ sung chặn validation client-side nếu chưa chọn Loại dịch vụ.
2. Tinh chỉnh `Resolve-ServicePackage` trong `sep-analyzer/sep_intake_helper.ps1` trả thêm `suggestedPackage` và `suggestedPkgReason`, giữ khóa cứng Bước 1 tích `Loại dịch vụ` đầu tiên ngay khi mở `Phiếu tiếp nhận`.
3. Kiểm tra cú pháp JS (`node --check`), AST PowerShell (`Parser::ParseFile`), gọi test thực tế endpoint `POST http://127.0.0.1:8787/api/intake` (`lookup_only`), dọn sạch lịch sử test trong `pc_intake_presets.json` và đồng bộ bản mới nhất sang `sep-bao-hanh-125lvv`.

---

## 7. LỖI VÀ VẤN ĐỀ KỸ THUẬT CẦN LƯU Ý

### 7.1. Lỗi nhỏ hiện có trong mã nguồn (chưa sửa trong bước bàn giao vì tuân thủ yêu cầu không sửa code)
1. **Đoạn route bị lồng dư thừa trong `sep-warranty-pc/server.js` (dòng `189–220`):**
   - Bên trong khối `if (req.method === 'GET' && url.pathname === '/doggo.jpg')`, khi không tìm thấy `doggo.jpg`, có một đoạn code bị dán nhầm kiểm tra `req.method === 'POST' && url.pathname === '/api/run-work-check'` và `/api/run-courses-check` (không bao giờ chạy tới vì khối ngoài đang lọc `req.method === 'GET'`).
   - Ngay bên dưới (dòng `322–356`), 2 route `POST /api/run-work-check` và `POST /api/run-courses-check` đã được khai báo lại ở cấp ngoài cùng nên **tính năng thực tế vẫn chạy hoàn toàn bình thường**, nhưng nên dọn bỏ đoạn dead code ở dòng `189–220` trong lần chỉnh sửa tới.
2. **Đường dẫn tuyệt đối cục bộ trong một số script PowerShell:**
   - `sync_staff_schedule_gemini.ps1` có tham số mặc định `$OutScheduleJson = 'C:\Users\ASUS\.gemini\antigravity\scratch\sep-warranty-pc\weekly_staff_schedule.json'`.
   - `run_manual_work_check.ps1` và `run_manual_courses_check.ps1` tham chiếu đường dẫn cứng `$tgScript = 'C:\Users\ASUS\.gemini\antigravity\scratch\telegram-notifier\send_telegram.ps1'`. Nếu chuyển sang máy PC khác, cần đổi sang đường dẫn tương đối hoặc biến cấu hình.

### 7.2. Những giải pháp kỹ thuật đã thử nhưng THẤT BẠI (Cấm lặp lại để tránh lỗi!)
1. **Nạp `UIAutomationClient` chung tiến trình với `sep_intake_helper.ps1` (Gây lệch tọa độ DPI 175%):**
   - Khi gọi `Add-Type -AssemblyName UIAutomationClient`, Windows tự chuyển tiến trình PowerShell sang chế độ Physical DPI Awareness (`2800x1800` ở mức phóng đại 175%), trong khi `SEP.Shell.exe` chạy ở System/Logical DPI (`1600x900`), làm `SetCursorPos` và `GetWindowRect` click lệch hoàn toàn ra ngoài cửa sổ!
   - **Giải pháp đúng đang dùng:** Giữ `sep_intake_helper.ps1` thuần Win32 + MSAA (`Accessibility.dll`), tuyệt đối không nạp `UIAutomationClient` vào script điều khiển `SEP.Shell`, và luôn nội suy tọa độ click theo tỷ lệ tương đối giữa `accLocation` và `GetWindowRect`.
2. **Gọi `ForceFg` (có gửi phím `ALT` `keybd_event(0x12)`) khi popup `SearchLookUpEdit` của DevExpress đang mở:**
   - Để vượt qua cơ chế chống cướp focus của Windows, `ForceFg` gửi phím `ALT` giả trước `SetForegroundWindow`. Tuy nhiên, khi một dropdown `SearchLookUpEdit` (`Loại dịch vụ`, `Lỗi dự kiến`, `Kiểm tra`, `Thu ngân`, `Quản lý`, `Chuyển sang`) vừa mở ra, phím `ALT` sẽ **lập tức đóng sập popup dropdown** trước khi chuột kịp click vào dòng dữ liệu!
   - **Giải pháp đúng đang dùng:** Hàm `ClickGridRow` có tham số `bool forceForeground = true`; khi click vào lưới bên trong popup dropdown đang mở, bắt buộc truyền `forceForeground = false`!
3. **Double-click (`DoubleClickAt`) vào dòng trong `SearchLookUpEdit` của DevExpress:**
   - Khác với lưới modal `Tìm vật tư`, popup `SearchLookUpEdit` nhận **Single-Click (`doubleClick = false`)** là chọn ngay và tự đóng popup. Nếu dùng `DoubleClickAt`, cú click thứ 2 sẽ bắn xuyên xuống control nằm phía sau popup trên form chính, gây nhảy focus hoặc mở nhầm ô khác.
4. **Đọc `GetAccValue` (có fallback sang `accName`) để kiểm tra xem `SearchLookUpEdit` đã chọn được giá trị chưa:**
   - Khi một `SearchLookUpEdit` chưa có giá trị (`accValue == ""`), `GetAccValue` fallback về `accName` (ví dụ trả về chuỗi `'Kiểm tra'`), khiến code tưởng nhầm đã chọn xong!
   - **Giải pháp đúng đang dùng:** Phải dùng `GetOnlyAccValue(hwnd)` (chỉ đọc `get_accValue(0)`) khi verify giá trị của `SearchLookUpEdit`.
5. **Dùng `GetWindowText` trực tiếp để đọc nội dung ô `EDIT` thuộc tiến trình khác (`SEP.Shell.exe`):**
   - Trong Win32 API, `GetWindowText` không gửi `WM_GETTEXT` sang tiến trình khác đối với child edit controls nên luôn trả về chuỗi rỗng `""`.
   - **Giải pháp đúng đang dùng:** Hàm `GetText(IntPtr h)` phải fallback sang `SendMessage(h, WM_GETTEXTLENGTH, ...)` + `SendMessage(h, WM_GETTEXT, ...)`.
6. **Dựa vào thứ tự cột trong `Vùng Tiêu đề đầu` của lưới DevExpress:**
   - Khi nhân viên kéo sắp xếp lại cột trên SEP, thứ tự child trong `Vùng Tiêu đề đầu` có thể khác thứ tự ô trong từng dòng dữ liệu.
   - **Giải pháp đúng đang dùng:** `ReadGridAll` đọc `accName` của các ô ở Dòng 0 (`"<Tên cột> row0"`) để suy ra chính xác thứ tự cột hiển thị thực tế.
7. **Dùng regex non-greedy `.*?` để bắt khối JSON lịch làm việc từ Gemini:**
   - Vì object JSON `{"sep_staff_schedule":true,"days":{"21/12/2026":{...}}}` có các dấu `}` lồng nhau của từng ngày, `.*?` sẽ cắt cụt ngay ở ngày đầu tiên.
   - **Giải pháp đúng đang dùng:** Dùng biểu thức cân bằng 1 cấp ngoặc nhọn `\{\s*"sep_staff_schedule"\s*:\s*true\s*,\s*"days"\s*:\s*\{(?:[^{}]|\{[^{}]*\})*\}\s*\}`.

### 7.3. Những phần dễ phát sinh lỗi khi chỉnh sửa
- **Thứ tự thao tác trên `View_TiepNhan` (`sep_intake_helper.ps1`):** Tuyệt đối không đảo `Bước 1 (Loại dịch vụ)` xuống sau `Bước 2 (Điện thoại)` hoặc `Bước 3 (Chọn phiếu bán)`, và không đảo `Bước 5 (Lỗi dự kiến)` xuống sau `Bước 6 (Mô tả lỗi)`.
- **Xung đột chuột/bàn phím khi chạy song song:** Mọi API trên `server.js` có tương tác với cửa sổ `SEP.Shell` đều phải đi qua biến khóa `sepBusy`. Không chạy 2 lệnh điều khiển UI cùng lúc.
- **Khoảng ngày tối đa 24 tháng trên popup `Chọn phiếu bán`:** Không bao giờ truyền khoảng `Từ ngày` → `Đến ngày` vượt quá 24 tháng (luôn giữ `22–23` tháng) nếu không SEP sẽ bật MessageBox báo lỗi chặn đứng luồng chọn hóa đơn.

---

## 8. HƯỚNG DẪN CHẠY VÀ BUILD

### 8.1. Chuẩn bị file cấu hình (Không lưu trong Git)
Trước khi chạy trên môi trường mới, tạo 3 file cấu hình từ các file mẫu có sẵn (không commit các file thật):
1. `sep-analyzer/firebase_sync_config.json` (copy từ `sep-analyzer/firebase_sync_config.example.json`):
   - Các khóa JSON cần điền: `projectId`, `webApiKey`, `syncEmail`, `syncPassword`, `shopDocId` (`"CPS-HCM-Q09-125LVV"`).
2. `sep-analyzer/sep_login_config.json` (copy từ `sep-analyzer/sep_login_config.example.json`):
   - Các khóa JSON cần điền: `exePath` (`"C:\\SEP\\CPS\\HCM\\SEP.Shell.exe"`), `username`, `password`.
3. `sep-warranty-android/local.properties` (copy từ `sep-warranty-android/local.properties.example`):
   - Các khóa cần điền: `sdk.dir`, `firebase.projectId`, `firebase.webApiKey`, `firebase.syncEmail`, `firebase.syncPassword`.

### 8.2. Cài đặt Dependencies & Chạy ứng dụng PC (Development / Production)
Ứng dụng PC **không dùng thư viện ngoài (`0` npm packages)** nên không cần chạy `npm install`.

- **Cách 1 — Chạy như người dùng cuối (Khởi động ngầm server + mở cửa sổ App Mode):**
  ```powershell
  wscript.exe "C:\Users\ASUS\.gemini\antigravity\scratch\sep-bao-hanh-125lvv\sep-warranty-pc\SEP_Bao_Hanh_PC.vbs"
  ```
- **Cách 2 — Chạy server trực tiếp trên terminal để xem log debug (`[REMOTE_SYNC]`, HTTP logs):**
  ```powershell
  # Kiểm tra xem cổng 8787 đã có tiến trình node.exe nào đang lắng nghe chưa:
  Get-NetTCPConnection -LocalPort 8787 -ErrorAction SilentlyContinue

  # Nếu chưa chạy, khởi động server:
  node "C:\Users\ASUS\.gemini\antigravity\scratch\sep-bao-hanh-125lvv\sep-warranty-pc\server.js"
  ```
  Sau đó mở trình duyệt tại `http://127.0.0.1:8787`. *(Lưu ý: `server.js` đọc `index.html` trực tiếp từ ổ đĩa ở mỗi request `GET /`, nên khi sửa `index.html` chỉ cần bấm `F5` trên trình duyệt, không cần restart `node.exe`; khi sửa `server.js` thì cần restart tiến trình `node.exe`.)*

### 8.3. Lệnh Kiểm thử (Testing & Syntax Validation)
- **Kiểm tra cú pháp JavaScript backend & inline frontend (Windows PowerShell):**
  ```powershell
  node --check "C:\Users\ASUS\.gemini\antigravity\scratch\sep-bao-hanh-125lvv\sep-warranty-pc\server.js"

  $html = [System.IO.File]::ReadAllText("C:\Users\ASUS\.gemini\antigravity\scratch\sep-bao-hanh-125lvv\sep-warranty-pc\index.html", [System.Text.Encoding]::UTF8)
  $js = [regex]::Match($html, '(?s)<script>(.*)</script>').Groups[1].Value
  $tmp = Join-Path $env:TEMP "sep_ui_check.js"
  [System.IO.File]::WriteAllText($tmp, $js, [System.Text.Encoding]::UTF8)
  node --check $tmp
  Remove-Item $tmp -Force
  ```
- **Kiểm tra cú pháp AST PowerShell cho script tự động hóa:**
  ```powershell
  $tokens = $null; $errors = $null
  [void][System.Management.Automation.Language.Parser]::ParseFile(
    "C:\Users\ASUS\.gemini\antigravity\scratch\sep-bao-hanh-125lvv\sep-analyzer\sep_intake_helper.ps1",
    [ref]$tokens, [ref]$errors
  )
  if ($errors.Count -gt 0) { $errors } else { "PS1_SYNTAX_OK" }
  ```
- **Chạy Unit Test tính ngày làm việc trên Android (`BusinessCalendarTest.kt`):**
  ```powershell
  Set-Location "C:\Users\ASUS\.gemini\antigravity\scratch\sep-bao-hanh-125lvv\sep-warranty-android"
  .\gradlew.bat testDebugUnitTest
  ```

### 8.4. Lệnh Build Android & Triển khai Firestore Rules
- **Build APK Debug / Release cho Android:**
  ```powershell
  Set-Location "C:\Users\ASUS\.gemini\antigravity\scratch\sep-bao-hanh-125lvv\sep-warranty-android"
  .\gradlew.bat assembleDebug
  # File APK xuất ra tại: app\build\outputs\apk\debug\app-debug.apk
  ```
- **Triển khai Firestore Security Rules (nếu thay đổi `firestore.rules`):**
  ```powershell
  Set-Location "C:\Users\ASUS\.gemini\antigravity\scratch\sep-bao-hanh-125lvv\sep-warranty-android"
  npx -y firebase-tools@latest deploy --only firestore:rules --non-interactive
  ```

### 8.5. Các biến môi trường và khóa cấu hình (Chỉ ghi tên, không ghi giá trị bí mật)
- Biến môi trường hệ thống / CI (nếu dùng Firebase CLI không tương tác):
  - `FIREBASE_TOKEN` hoặc `GOOGLE_APPLICATION_CREDENTIALS`
  - `ANDROID_HOME` / `ANDROID_SDK_ROOT`
  - `JAVA_HOME` (trỏ tới JDK 17)
- Khóa cấu hình trong `firebase_sync_config.json` & `local.properties`:
  - `projectId` / `firebase.projectId`
  - `webApiKey` / `firebase.webApiKey`
  - `syncEmail` / `firebase.syncEmail`
  - `syncPassword` / `firebase.syncPassword`
  - `shopDocId`
- Khóa cấu hình trong `sep_login_config.json`:
  - `exePath`, `username`, `password`

---

## 9. LỊCH SỬ QUYẾT ĐỊNH & QUY TẮC CỦA CHỦ DỰ ÁN

### 9.1. Tổng hợp các yêu cầu nghiệp vụ người dùng đã đưa ra qua các phiên làm việc
1. **Tích hợp trực tiếp vào App PC sẵn có:** Người dùng yêu cầu tích hợp tính năng lên phiếu tiếp nhận trực tiếp thành một phần của ứng dụng **SEP Bảo Hành • 125LVV (PC)** (`http://127.0.0.1:8787`), không tách thành web rời rạc bên ngoài.
2. **Quy tắc chọn `Loại dịch vụ`:**
   - Phải là **thao tác đầu tiên** khi mở phiếu tiếp nhận trên `SEP.Shell` vì sau khi lên SĐT / chọn phiếu bán sẽ bị khóa không sửa lại được.
   - Phải tạo **1 khung chọn riêng trên giao diện App** để người dùng chủ động tích chọn cho chắc chắn trước khi mở phiếu.
   - Ánh xạ gợi ý chuẩn: Mua `< 30` ngày có BH = `Thẩm định`; Kèm BH 1 đổi 1 = `Bảo hành 1 đổi 1`; Kèm BH rơi vỡ rơi nước = `Bảo hành RV-RN (chưa rơi)`; Còn hạn cột `BHTC` = `Bảo hành hãng`; Quá hạn cột `BHTC` = `Sửa chữa dịch vụ`.
3. **Quy tắc cố định các trường trên `Phiếu tiếp nhận`:**
   - `Kiểm tra`: Luôn điền mã nhân viên **`S03054`** (và bỏ ô nhập NV Kiểm tra khỏi UI).
   - `Tài khoản`: Mặc định bỏ tích.
   - `Mật khẩu`: Chỉ giữ tích đối với Laptop (bao gồm MacBook); bỏ tích với mọi sản phẩm không phải Laptop.
   - `Lỗi dự kiến`: Tự tích lỗi gần giống với mô tả lỗi.
   - `Mô tả lỗi`: Tự động chèn câu hẹn `5-7 ngày làm việc` (cho `Thẩm định`, `Bảo hành 1 đổi 1`, `Bảo hành RV-RN (chưa rơi)`) hoặc `7 - 14 ngày làm việc` (cho `Bảo hành`, `Sửa chữa dịch vụ`, `Bảo hành hãng`, `Bảo hành RV-RN`, `Bảo hành dịch vụ`).
   - `Chuyển sang`: Chọn **`CPSPBH`** (*Phòng bảo hành CellphoneS*) và tích bộ phận nhận **`Điều phối`**.
   - `Thu ngân` & `Quản lý`: Cho ô chọn trước gồm 2 Thu ngân (`Ngô Việc Liên - S11879`, `Trình Thị Mỹ Duyên - S05518`) và 2 Quản lý (`Lê Văn Tuấn - S10364`, `Quách Lê Anh Thi - S01552`), đồng thời đọc lịch ca từ hội thoại chatbot Google Gemini **`Lịch làm việc cá nhân tuần`** để tự đặt theo ca.
   - `Email`: Mặc định `null@gmail.com` nếu thiếu; riêng **đồ Apple bắt buộc để trống** để người dùng tự điền email chính xác của khách.

### 9.2. Những quyết định kỹ thuật & Phương án đã từ chối
- **Từ chối dùng Browser Agent / Chụp ảnh màn hình (Screenshot Vision) để đọc dữ liệu PC:** Tốn nhiều token/credit, chậm và làm gián đoạn chuột/màn hình của người dùng. Thay bằng C# P/Invoke Win32 + MSAA (`IAccessible`) cho `SEP.Shell` và `.NET UIAutomation` cho `Lark Desktop` / `Chrome`.
- **Từ chối tự động bấm nút `Lưu` trên `SEP.Shell`:** Phiếu bảo hành sau khi Lưu sẽ sinh mã SO chính thức trên hệ thống ERP toàn công ty và rất khó hủy/sửa loại dịch vụ. Hệ thống chỉ điền sẵn tối đa và dừng lại để nhân viên kiểm tra + đính kèm ảnh/video rồi tự bấm Lưu.
- **Từ chối quét Khóa học / HaraWorks trên cửa sổ Chrome cá nhân của người dùng:** Thay bằng `run_chrome_checks_desktop2.ps1` mở một profile Chrome riêng (`SepBotChromeProfile`) ở tọa độ ngoài màn hình (`-2400, 100`) với cờ `SWP_NOACTIVATE` để không cướp focus khi nhân viên đang làm việc, xử lý xong tự gửi `WM_CLOSE`.

### 9.3. Quy tắc vận hành BẮT BUỘC của chủ dự án (Codex phải tuân thủ nghiêm ngặt)
1. **Đọc trực tiếp từ ứng dụng PC — KHÔNG chụp ảnh màn hình** để định vị tọa độ.
2. **Không chạy các script điều khiển ứng dụng PC trong sandbox bị cô lập tiến trình/mạng** (vì Win32 `EnumWindows` / MSAA cần truy cập trực tiếp desktop session của Windows).
3. **Tự mở ứng dụng nếu máy tính đang bật** (ví dụ `SEP.Shell`, `Chrome`) rồi thao tác; nhưng **dừng sớm ngay lập tức nếu máy tính tắt nguồn / khóa phiên desktop / không kết nối được ứng dụng**, không retry vô tận.
4. **Quy trình chuẩn kiểm tra Khóa học + HaraWorks:** Luôn gọi duy nhất `sep-analyzer/run_chrome_checks_desktop2.ps1` và bỏ qua kiểm tra Lark trong luồng đó (vì Lark đã có luồng riêng).
5. **Không tự ý thay đổi:** Các quy tắc câu hẹn 5–7 / 7–14 ngày, mã NV `S03054`, danh sách 4 nhân sự Thu ngân/Quản lý, quy tắc để trống Email Apple, quy tắc chọn `Loại dịch vụ` đầu tiên, và cơ chế làm mới thủ công trên Android.

---

## 10. KẾ HOẠCH TIẾP THEO (ĐỀ XUẤT CHO OPENAI CODEX)

### 10.1. Danh sách công việc theo thứ tự ưu tiên
1. **[Ưu tiên 1 — Đồng bộ đường dẫn Runtime & Dọn code nhỏ]:**
   - Kiểm tra xem người dùng muốn tiếp tục chạy live `node.exe` từ `C:\Users\ASUS\.gemini\antigravity\scratch\sep-warranty-pc` hay thống nhất trỏ toàn bộ shortcut (`SEP_Bao_Hanh_PC.vbs`, Windows Task Scheduler) về thẳng thư mục Git monorepo `C:\Users\ASUS\.gemini\antigravity\scratch\sep-bao-hanh-125lvv\sep-warranty-pc` để không bao giờ phải copy đồng bộ 2 nơi.
   - Dọn bỏ khối điều kiện lồng dư thừa (dead code) ở dòng `189–220` trong `sep-warranty-pc/server.js`.
   - Đổi đường dẫn mặc định `$OutScheduleJson` trong `sep-analyzer/sync_staff_schedule_gemini.ps1` sang đường dẫn tương đối `Join-Path $PSScriptRoot '..\sep-warranty-pc\weekly_staff_schedule.json'`.
2. **[Ưu tiên 2 — Kiểm tra và Commit Git]:**
   - Sau khi người dùng xác nhận ổn định các thay đổi của tính năng `➕ Lên phiếu tiếp nhận`, kiểm tra `git status` & `git diff` (đảm bảo không lọt bất kỳ thông tin nhạy cảm hay dữ liệu khách hàng nào vào staging) và commit/push lên nhánh `main` của repo `sep-bao-hanh-125lvv`.
3. **[Ưu tiên 3 — Cải tiến trải nghiệm Lên phiếu tiếp nhận theo phản hồi thực tế tại quầy]:**
   - Bổ sung thêm các từ khóa mã lỗi thực tế phát sinh tại quầy vào hàm `Resolve-ExpectedError` trong `sep-analyzer/sep_intake_helper.ps1` (nếu có trường hợp mô tả lỗi đặc thù chưa khớp đúng mã lỗi mong muốn trong 42 mã của SEP).
   - Hỗ trợ chọn nhanh/gợi ý `Địa chỉ khách hàng` mặc định (ví dụ `"TP. Thủ Đức, TP. Hồ Chí Minh"`) khi khách mới chưa có địa chỉ Smember trên SEP (nếu người dùng đồng ý).

### 10.2. Các file cần chỉnh sửa tương ứng
- Dọn dead code & chuẩn hóa đường dẫn:
  - `sep-warranty-pc/server.js`
  - `sep-analyzer/sync_staff_schedule_gemini.ps1`
- Tinh chỉnh từ điển mã lỗi / quy tắc điền form SEP:
  - `sep-analyzer/sep_intake_helper.ps1`
  - `sep-warranty-pc/index.html`

### 10.3. Đề xuất bước đầu tiên để OpenAI Codex bắt tay vào ngay
Khi mở dự án trong OpenAI Codex tại thư mục gốc `C:\Users\ASUS\.gemini\antigravity\scratch\sep-bao-hanh-125lvv`:
1. Đọc file `CODEX_HANDOFF.md` này đầu tiên để nắm toàn bộ ràng buộc nghiệp vụ của `SEP.Shell` (đặc biệt là quy tắc khóa `Loại dịch vụ` của DevExpress và các bẫy Win32/MSAA DPI ở Mục 7.2).
2. Kiểm tra tiến trình `node.exe` đang chạy cổng `8787` bằng `Get-CimInstance Win32_Process -Filter "name='node.exe'" | Select-Object ProcessId, CommandLine` để biết rõ server đang chạy từ thư mục `sep-bao-hanh-125lvv\sep-warranty-pc` hay thư mục ngoài `scratch\sep-warranty-pc` trước khi sửa code.
3. Thực hiện Mục **Ưu tiên 1** (dọn khối route dư dòng `189–220` trong `sep-warranty-pc/server.js` và chuẩn hóa đường dẫn tương đối trong `sep-analyzer/sync_staff_schedule_gemini.ps1`), sau đó sẵn sàng nhận yêu cầu tính năng mới từ người dùng.
