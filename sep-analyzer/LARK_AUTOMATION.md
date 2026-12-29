Bộ đọc Lark Desktop tự động đã được tích hợp vào luồng kiểm tra hiện có.

read_lark_pbh.ps1 dùng PowerShell, Win32 và UI Automation để đọc thẻ tin và chuỗi trả lời của đúng nhóm. Chương trình lấy liên kết bằng lệnh Copy Message Link của Lark, lưu nội dung và link theo SO vào cache cục bộ. Các lần kiểm tra chạy bằng mã trên PC và không gọi mô hình AI, không chụp ảnh màn hình, không gửi tin nhắn Lark.

Hai nhóm được hỗ trợ là PBH_125LVV_HCM và 125LVV _ NHẬP CŨ - ĐỔI LỖI. Bộ đọc chọn nhóm từ thanh bên Lark bằng phần tử UIA có tên khớp. Nếu nhóm chưa hiện trong thanh bên, chương trình trả LARK_GROUP_NOT_VISIBLE_IN_SIDEBAR và giữ nguyên cache. Chương trình không nhập từ khóa vào ô soạn tin.

Lark cần đang đăng nhập trên phiên Windows mở khóa. Khi lấy link mới, chương trình cần đưa Lark ra trước, chuyển nhóm và cuộn đến tin nhắn. Nếu người dùng chuyển sang ứng dụng khác giữa lượt thao tác, chương trình dừng lượt đó để tránh bấm nhầm. Chế độ SilentOnly chỉ đọc nhóm đang mở và dùng link đã lưu, không đổi nhóm hay sao chép link mới.

Một lượt mặc định xử lý tối đa 2 vùng lịch sử, thử lấy 8 link và có ngân sách 30 giây cho vòng đọc. Lark chỉ cung cấp các tin đã được ứng dụng nạp. Cache lưu kết quả giữa các lượt, lượt sau bổ sung phần còn thiếu. Cache cũ tiếp tục được dùng khi Lark chưa mở hoặc không truy cập được nhóm.

Kết quả sửa, tình trạng, ghi nhận ngoại quan và thông báo chuyển về được phân loại riêng. Tin chuyển về không xóa kết quả sửa. Nội dung đầy đủ nằm trong result_text, message_url trỏ đến nguồn kết quả và return_message_url trỏ đến nguồn chuyển hàng. Thời điểm observed_at là thời điểm đọc, không được coi là thời gian gửi tin.

merge_lark_results.ps1 thêm lark_result_text, lark_result_url và lark_return_url vào dữ liệu xuất của sync_app_sep.ps1. Giá trị ket_qua_sua từ SEP giữ nguyên. Trình đọc không gọi Firebase hay Telegram. Việc đẩy Firebase và gửi báo cáo vẫn thuộc các luồng sẵn có khi người dùng chạy chúng.

Các tệp read_lark_pbh.ps1 và merge_lark_results.ps1 là mã nguồn, không cần build. Bản sao trước thay đổi nằm ở thư mục lark-backup được ghi trong work/preview/lark-last-backup.txt. Chưa tạo EXE hoặc APK mới.

Đã kiểm tra đọc và lấy link thật ở cả hai nhóm, chạy hai lần liên tiếp trong cùng tiến trình PowerShell, giữ link cache, chặn hai bộ đọc chạy chồng, ghép đúng SO, loại URL sai miền và giữ nguyên kết quả SEP. Các SO không có tin được nạp sẽ không được tự tạo link.

Chỉ nội dung và link đã quan sát được từ ứng dụng Lark được lưu. Không đọc cơ sở dữ liệu mã hóa hay lấy cookie đăng nhập của Lark.

Bản tối ưu lưu trạng thái đã xử lý của từng nguồn tin trên ổ đĩa trong 30 ngày kể từ lần xử lý đầy đủ. Khi nội dung cả thẻ tin và chuỗi trả lời không đổi, bộ đọc dùng kết quả cùng link đã lưu, bỏ qua phân tích và thao tác lấy link. Tin còn thiếu link được thử lại trong lượt có quyền thao tác. Tin hoặc trả lời thay đổi tạo dấu nhận diện mới nên được xử lý lại. Sau 30 ngày, dữ liệu cũ hết hạn và được kiểm tra đầy đủ lại.

Thuộc tính văn bản UI Automation được đọc theo lô để giảm số lần gọi qua tiến trình Lark. Vẫn cần đối chiếu nội dung hiện tại để nhận ra cập nhật. Không khóa một SO vĩnh viễn vì SO đó đã từng được kiểm tra. Nếu trang chỉ có tin đã kiểm tra, chương trình không quét thêm trang lần nữa trong cùng lượt.