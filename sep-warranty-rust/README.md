# SEP Bảo Hành — 125LVV • PC 1.7.1

Thư mục này nằm cùng cấp với sep-warranty-pc, sep-warranty-android và sep-analyzer trong dự án. Giao diện lấy từ mã gốc lúc build. Mẫu Slint cũ không được biên dịch.

## PC Windows

PC 1.7.1 cập nhật quy tắc tiếp nhận, phân biệt dòng sản phẩm/dịch vụ và đồng nhất Ngày hẹn trả với SLA. Xem [quy tắc và kiểm tra](web/INTAKE-1.7.1.md). Các ghi chú 1.7.0 bên dưới mô tả nền giao diện của phiên bản này.

Bản PC 1.7.0 dùng giao diện mới đã duyệt trong `web/`, giữ luồng tiếp nhận gốc. Chạy `npm ci --prefix web`, `npm run build --prefix web`, rồi `cargo build --locked --release --bin sep-warranty-pc`. Không ghi đè file nguồn `../sep-warranty-pc/index.html` vì bước build lấy luồng tiếp nhận từ đó. EXE nhúng giao diện và tài nguyên, vẫn dùng script và dữ liệu đã cài trên máy. Shortcut Desktop hiện trỏ bản 1.7.0. Các mô tả giao diện gốc và shortcut 1.6.2 bên dưới là ghi chú phiên bản cũ.

Để thử riêng, đặt `SEP_ROOT` đến thư mục dữ liệu thử, `SEP_PORT` đến cổng loopback từ 1024 và `SEP_NO_WINDOW=1` để không mở trình duyệt. Mặc định dùng 127.0.0.1:8787. HTTP trả `X-SEP-Version` để nhận biết phiên bản đang chạy.

Chạy `cargo build --locked --release --bin sep-warranty-pc` bằng Rust MSVC. Mở `target/release/sep-warranty-pc.exe`. Khi cổng 8787 trống, EXE khởi động server Rust. Nếu server Node của SEP đã chạy, EXE kiểm tra đường dẫn và dữ liệu rồi mở lại bằng Chrome hoặc Edge. Dùng tham số --switch-to-rust để yêu cầu chuyển từ Node sang Rust khi hết tác vụ.

Máy hiện tại dùng dữ liệu trong `%USERPROFILE%\.gemini\antigravity\scratch`. Có thể đặt SEP_ROOT trỏ đến thư mục cha của sep-analyzer và sep-warranty-pc. Các thư mục này cần có các script, lịch ca và cấu hình gốc. EXE không chứa tài khoản hoặc dữ liệu đơn. Để quay lại Node, đợi hết tác vụ, dừng tiến trình sep-warranty-pc.exe trong Task Manager, rồi mở SEP_Bao_Hanh_PC.vbs gốc. Shortcut SEP Bao Hanh PC trên Desktop trỏ đến bản 1.6.2. Bản sao shortcut cũ nằm trong outputs/SEP-Bao-Hanh-PC-Node-original.lnk.

Rust thay server.js, đọc và lưu JSON, quản lý trạng thái bận, lịch ca, lịch sử tra cứu, ghi chú và lệnh Firestore. Giao diện dùng index.html gốc với đoạn nối kết quả phân tích từ Rust vào evaluateAll. Nếu cửa sổ mở qua nửa đêm, giao diện dùng cách tính gốc cho đến lần tải dữ liệu mới. Script PowerShell và C# gốc vẫn đảm nhiệm thao tác trên SEP, Lark, Chrome, đẩy dữ liệu từ SEP và báo cáo. Nhân viên kiểm tra và tự lưu phiếu. Bản này giữ cách điền ngày hẹn hiện tại của script gốc.

## Android

Cần JDK 17, Android SDK 35, NDK r30, Python 3, Rust stable và cargo-ndk 4.1.2. Chạy `powershell -NoProfile -File .\build-android.ps1`. Kết quả tại `android-build/app/build/outputs/apk/debug/app-debug.apk`. Thư mục android-build được tạo khi build. Chỉnh sửa ở các file nguồn thay vì sửa bản sinh tự động.

Ứng dụng giữ mã com.cps.sepwarranty, phiên bản 1.6.1 (10), Room v9, giao diện Compose và thao tác đồng bộ thủ công. Chỉ cài đè khi chữ ký tương thích. Nên xuất bản sao lưu JSON từ app cũ trước khi cập nhật. Nếu chữ ký khác, giữ ứng dụng cũ và dùng đúng khóa để ký lại. Bản Slint thử nghiệm có mã com.cps.sepwarranty.rust riêng.

prepare_android.py lấy cấu hình công khai từ local.properties nhưng bỏ mật khẩu. Nếu mật khẩu trước đây chỉ có trong BuildConfig, nhập lại mật khẩu đồng bộ trong Cài đặt. RustCore.kt nối Compose với thư viện libsep_warranty.so qua JNI. CloudAdapter.kt dùng lại mô hình dữ liệu của app cũ. Room, SharedPreferences, JSON sao lưu, chia sẻ, điều hướng và giao diện vẫn dùng Kotlin. Rust xử lý phân nhóm, SLA, ngày nghỉ, cảnh báo, thời gian chuyển kho. Android dùng HttpsURLConnection cho Firebase Auth và Firestore. Các quy tắc chờ trả và nội dung nhãn PC/Android được giữ riêng.

## Android OPPO Find X9 Pro 1.6.7

Chạy powershell -NoProfile -ExecutionPolicy Bypass -File .\build-findx9.ps1 trong thư mục này. APK ở android-findx9/app/build/outputs/apk/release/app-release.apk. Bản riêng dùng ARM64, LSE, dotprod và ThinLTO. Gradle tạo bản release ký bằng khóa debug cục bộ để cập nhật bản nội bộ. Không phân phối công khai. Sao lưu JSON trước khi cài. Gói dùng cách giải nén thư viện lúc cài và chữ ký đã xác minh v2/v3. Mã phiên bản 16 cao hơn bản 1.6.1 nên Android có thể chặn cài lùi.

Khi dữ liệu Room thay đổi, Dispatchers.Default chạy phần phân tích phiếu. Mỗi lần gọi Rust xử lý tối đa 64 phiếu với cùng ngày và lịch nghỉ, giữ thứ tự đầu vào. Giao diện vẫn lấy từ dự án Android gốc.

Android dùng lại toàn bộ giao diện gốc. Bốn lệnh SYNC_SEP, CHECK_STOCK, RUN_WORK_CHECK và RUN_COURSES_CHECK dùng chung xác thực Firebase. Bản thông thường cần cấu hình tài khoản trong Cài đặt.

Để tạo APK cá nhân 1.6.7, chạy powershell -NoProfile -ExecutionPolicy Bypass -File .\build-findx9.ps1 -PrivateSync. Bản cá nhân dùng cấu hình Firebase từ local.properties của dự án Android gốc và ưu tiên cấu hình này kể cả khi máy từng lưu mật khẩu khác. Không chia sẻ APK hoặc thư mục bản dựng vì có chứa thông tin đăng nhập. Không đưa local.properties vào kho mã nguồn.
