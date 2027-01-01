# AURA+ — iOS 1.0 (dự án Xcode)
Đây là mã nguồn ứng dụng iOS, **chưa phải IPA**. Dự án được chuẩn bị trong môi trường Linux nên chưa thể biên dịch và kiểm thử Xcode/iPhone. Không có chứng chỉ, Apple Account, provisioning profile hoặc bí mật ký trong ZIP.

## Cài trên iPhone bằng Xcode (Mac)
1. Giải nén ZIP và mở AURA.xcodeproj trong Xcode hỗ trợ phiên bản iOS của iPhone.
2. Xcode > Settings > Accounts: đăng nhập Apple Account cá nhân.
3. Chọn target AURA > Signing & Capabilities. Bật Automatically manage signing, chọn Team (Personal Team hoặc Developer Program). Nếu cần, đổi Bundle Identifier từ com.haodang.auraplus thành ID duy nhất của bạn.
4. Kết nối iPhone, tin cậy máy Mac và bật Developer Mode nếu được yêu cầu. Chọn iPhone ở destination, bấm Run. Không cần App Store.
5. Nếu có provisioning phù hợp và muốn tệp IPA: Product > Archive, mở Organizer, Distribute App, phương thức xuất cho thiết bị đã đăng ký phù hợp tài khoản. Không chọn App Store nếu chỉ dùng cá nhân. Personal Team miễn phí phù hợp việc Run trực tiếp và thường phải cài lại sau 7 ngày; khả năng xuất IPA phụ thuộc provisioning và kiểu phân phối.
6. Mở app > Lịch nhiệm vụ > Bật thông báo nhiệm vụ > Cho phép. Bấm Thử chuông sau 5 giây để thử cả khi khóa màn hình. Kiểm tra Cài đặt > Thông báo > AURA+ > Âm thanh.

## Chuyển tiến độ từ PWA
- Trong AURA+ trên Safari/màn hình chính: Cài đặt > Xuất bản sao lưu. Lưu tệp JSON vào Files.
- Trong bản iOS mới: Cài đặt > Khôi phục bản sao lưu, chọn JSON. Sau đó bật thông báo; giờ lịch và XP được nhập từ bản sao lưu. Cài đặt âm thanh có thể cần chỉnh lại. Hai bản app dùng kho dữ liệu riêng; không tự đồng bộ.
- Nếu đã nhập lịch AURA+ vào Lịch iPhone, tắt/xóa lịch cũ để tránh chuông trùng.

## Kiến trúc và giới hạn
- UIKit + WKWebView chứa toàn bộ giao diện hiện tại và assets, không truy cập server để dùng offline.
- Native UNUserNotificationCenter với UNCalendarNotificationTrigger lặp hằng ngày/hằng tuần, timezone Asia/Ho_Chi_Minh. 5/10/20 giây là WAV PCM 44.1 kHz được nhúng trong app. Khi app đóng, iOS trực tiếp xử lý thông báo. Không dùng Web Push, lịch iCloud hay background polling cho chuông.
- Âm cảnh báo tuân theo quyền iOS, chế độ Im lặng/Tập trung và âm lượng cảnh báo. Đây không phải Critical Alert, cũng không phải ứng dụng Đồng hồ báo thức của hệ thống. Các lịch lặp có thể vẫn nhắc nếu bạn đã hoàn thành công việc sớm.
- Giờ, bật/tắt từng nhiệm vụ và thời lượng âm được chuyển qua native bridge. Tối đa 63 lịch lặp (chừa 1 chuông thử); nếu thêm quá nhiều bài tập, giảm số lịch nhắc. Thông báo không cần Internet. Khi thay đổi giờ, mở app để cập nhật lịch hệ thống.
- Giao diện được tái sử dụng, không phải toàn bộ màn hình SwiftUI viết lại. Native lưu bản sao JSON trong Application Support.
- Các kiểm tra JavaScript, tài nguyên, tệp âm thanh và cấu trúc dự án đã thực hiện trên Linux; chưa có Xcode build/simulator test, chưa ký IPA, chưa kiểm thử phần thông báo trên thiết bị thật.

## AURA+ 1.2 — OTA giao diện và nội dung
- Cài đè IPA 1.2 bằng cùng Apple Account và bundle ID; sao lưu tiến độ trước.
- Khi mở app có Internet, iOS kiểm tra manifest tại repository hHaof/aura-plus-ios, xác thực kích thước và SHA-256 từng tệp; chỉ tải những tài nguyên mới. Áp dụng khi mở lại app hoặc tại Cài đặt > Cập nhật AURA+ > Áp dụng bản đã tải.
- App chỉ tải web assets từ repo cố định qua HTTPS; dữ liệu riêng/XP không được gửi lên GitHub. Manifest và checksum được tin cậy theo quyền ghi repo GitHub (không phải chữ ký số riêng).
- Phát hành cập nhật: sửa các tệp trong AURA/Web, chạy `python scripts/make-ota-manifest.py <revision-moi>` (số tăng dần), commit tất cả Web assets và ota/manifest.json cùng lúc. Không sửa hoặc đổi tên bridge native.js tùy tiện. Các thay đổi native Swift, entitlements, âm thanh đặt lịch nằm trong IPA vẫn cần build và ký lại.
- Khi offline, bản đã tải đầy đủ vẫn chạy. Có nút khôi phục giao diện gốc; bản không khởi động được sẽ bị bỏ qua. Việc ký cá nhân 7 ngày không được OTA thay thế.
- Không commit bản sao lưu tiến độ, thông tin Apple ID hoặc khóa bí mật lên repo public.

### Chuông ưu tiên Black T
Native 1.2 dùng chuông riêng 20 giây cho Quay Video. Trước khi build Xcode thủ công, chạy `python3 scripts/make-priority-alarm.py`; GitHub Actions tự thực hiện. Bản OTA r5 tương thích 1.1 (nội dung ưu tiên, âm báo thường); để nghe chuông riêng khi đóng app, cài IPA 1.2.
