PC 1.7.1 cập nhật quy tắc lên phiếu

- Sản phẩm không thuộc Apple mặc định Địa chỉ là TP Hồ Chí Minh, điền trước khi chọn hóa đơn vì bước đó có thể khóa ô. Apple giữ địa chỉ khách đang có để nhân viên kiểm tra. Nếu cập nhật một draft cũ đã bị SEP khóa và địa chỉ khác mặc định, app đưa vào danh sách cần kiểm tra, không gửi phím vào ô bị khóa.
- Tài khoản luôn bỏ tích. Mật khẩu chỉ bật với Laptop/MacBook, không dựa vào việc ô nhập mật khẩu trên app có dữ liệu cũ hay không.
- Ngoại quan giữ nội dung thực tế và thêm một lần câu Không tiếp nhận dữ liệu và các phụ kiện không liên quan đến máy.
- Ngày hẹn trả dùng giới hạn trên của SLA, 7 ngày làm việc cho Thẩm định, Bảo hành 1 đổi 1, Bảo hành RV-RN (chưa rơi), 14 ngày cho năm loại còn lại. Không đếm ngày tiếp nhận, thứ Bảy, Chủ nhật và lịch nghỉ đã cấu hình giống giao diện PC. Giữ giờ và phút của thời điểm tính. Lịch hiện cấu hình 2025–2028, dừng nếu vượt phạm vi.
- Giao diện PC và Rust ưu tiên loại dịch vụ đã xác định, không coi từ “thẩm định” trong câu mô tả mẫu là bằng chứng SLA ngắn.
- Dòng dịch vụ/gói bảo hành vẫn xuất hiện để tham khảo nhưng không thể chọn làm thiết bị. Chỉ tự khớp khi còn một sản phẩm thực tế theo S/N và hóa đơn. Trường hợp nhiều máy trùng thông tin phải chọn lại. Popup chọn phiếu bán cũng loại dòng dịch vụ và không chọn khi đồng điểm. Tìm vật tư chỉ tự chọn khi khớp đúng duy nhất tên sản phẩm.
- Sửa nhận diện input DevExpress để không đọc EDIT ở dòng trên khi Tên hàng chỉ có container readonly. Ưu tiên accValue thực tế, không lấy placeholder từ GetWindowText làm giá trị.
- Loại dịch vụ vẫn được chọn và xác minh đầu tiên, trước Điện thoại. Không tự bấm Lưu.

Kiểm tra

- PowerShell 5.1 chạy tests/intake_policies.Tests.ps1 thành công với trường hợp Lenovo và gói 1 đổi 1 trùng SPF5X7CRE, các trường hợp mơ hồ và tám mốc SLA.
- Tra cứu trực tiếp SEP với S/N trong ví dụ trả về năm dòng gồm một dịch vụ, tự chọn đúng laptop Lenovo.
- Trên draft Lenovo thực tế, đã đọc lại Địa chỉ TP Hồ Chí Minh, Tài khoản tắt, Mật khẩu bật và Ngoại quan giữ mô tả cũ kèm câu mẫu. Kiểm tra nhập/đọc DateTimePicker thành công bằng chính giá trị cũ, không thay đổi hạn khi form chưa chọn dịch vụ.
- Rust unit test và đối chiếu nghiệp vụ với JavaScript cho 35 SO thành công. Playwright xác nhận đủ tám dịch vụ, dòng dịch vụ bị vô hiệu hóa và payload chọn thiết bị đúng.
- Chưa lưu phiếu thật và không tự chọn dịch vụ cho draft đang mở.

Thay đổi chỉ được build cho PC. Không đóng gói APK Android trong lượt này.
