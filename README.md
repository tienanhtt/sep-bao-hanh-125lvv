# SEP Bảo Hành — 125LVV

Hệ thống quản lý phiếu bảo hành (SO) cho cửa hàng **CPS-HCM-Q09-125LVV**, gồm 3 thành phần đồng bộ qua Firebase Firestore:

1. **`sep-warranty-android/`**: Ứng dụng Android (Kotlin + Jetpack Compose + Room DB), tối ưu Dark Mode mềm, biểu đồ 5 cột tương tác, tính SLA tự trừ T7/CN/ngày lễ VN, nút **Submit hỏi PBH**, nút **Xin hàng → Đã xin hàng → Đã có hàng** (kèm trạng thái Kho đã nhận & YCC), và làm mới / check kho thủ công từ xa.
2. **`sep-warranty-pc/`**: Ứng dụng desktop Windows (Node.js + Edge App Mode trên `http://127.0.0.1:8787`) hiển thị 2 cột, hỗ trợ đồng bộ thủ công từ SEP, check tồn kho theo đúng `Mã hàng`, và lắng nghe lệnh làm mới từ xa từ điện thoại.
3. **`sep-analyzer/`**: Bộ script PowerShell đọc lưới SEP (`Tiếp nhận`, `Tồn kho hiện hành shop`, `Tồn kho hiện hành V2`), đối chiếu dữ liệu Lark (`PBH_125LVV_HCM`, `125LVV _ ĐƠN HÀNG`), đẩy snapshot lên Firestore và thông báo Telegram khi hàng đổi mới về shop.

## Cấu hình trước khi chạy

Các file chứa thông tin đăng nhập và dữ liệu khách hàng đã được loại trừ khỏi Git qua `.gitignore`. Hãy tạo lại từ các file mẫu:

- `sep-analyzer/firebase_sync_config.json` ← copy từ `firebase_sync_config.example.json`
- `sep-analyzer/sep_login_config.json` ← copy từ `sep_login_config.example.json`
- `sep-warranty-android/local.properties` ← copy từ `local.properties.example`
