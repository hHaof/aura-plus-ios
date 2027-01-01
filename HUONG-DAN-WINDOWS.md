# Cài AURA+ iOS từ máy Windows

**ZIP này là dự án và quy trình build, chưa phải IPA cài đặt.** Máy Windows không biên dịch iOS bằng Xcode trực tiếp. GitHub Actions cung cấp máy macOS để biên dịch AURA+. Sau đó bạn ký IPA bằng Apple Account trên Windows.

## Cách tự động (khuyên dùng)
1. Tải và giải nén toàn bộ ZIP vào một thư mục mới.
2. Cài Git for Windows (https://git-scm.com/download/win) và GitHub CLI (https://cli.github.com/). Mở lại cửa sổ Explorer sau khi cài.
3. Đăng ký hoặc đăng nhập GitHub trên trình duyệt. Bấm đúp BUILD-IPA-WINDOWS.cmd. Chọn Y nếu đồng ý tạo một repository PRIVATE và đưa mã nguồn app vào đó. Đăng nhập GitHub theo yêu cầu; KHÔNG nhập Apple ID vào GitHub.
4. Script tự tạo repository private, đẩy mã nguồn và mở tab Actions. Job "Build AURA+ IPA" sẽ tự chạy trên macOS. Nếu chưa chạy, chọn workflow đó và bấm Run workflow.
5. Khi job màu xanh, mở lần chạy, cuộn tới Artifacts, tải AURA-plus-1.2-IPA-unsigned và giải nén. Bên trong là AURA-plus-1.2-unsigned.ipa.
6. Nếu gặp lỗi đỏ, gửi log lỗi build cho ChatGPT. Lần build đầu chưa được thử trên macOS nên có thể cần điều chỉnh mã.

Cước: repo private dùng quota GitHub Actions của tài khoản; macOS tiêu tốn quota nhiều hơn Linux. Kiểm tra Billing & licensing / Actions trước khi chạy. Không có bí mật, Apple ID, chứng chỉ hay dữ liệu tiến độ thực tế trong source. Không đưa tệp backup cá nhân lên GitHub.

## Cách thủ công nếu không dùng CLI
- Tạo repository Private tại https://github.com/new. Đặt tên aura-plus-ios. Thêm README nếu muốn.
- Mở repository, Add file > Upload files. Kéo toàn bộ nội dung thư mục đã giải nén, bao gồm AURA, AURA.xcodeproj và .github. Đảm bảo file .github/workflows/build-ipa.yml có ở nhánh main, không nằm bên trong thư mục thừa. Nếu web upload bỏ thư mục .github, thêm file workflow qua Create new file.
- Commit lên main, mở Actions và chạy Build AURA+ IPA (nếu không tự chạy). Tải artifact như bước trên.

## Ký và cài IPA vào iPhone
1. Tải Sideloadly từ https://sideloadly.io/ trên Windows. Cài iTunes và iCloud theo liên kết chính thức do trang Sideloadly hướng dẫn.
2. Cắm iPhone qua USB, mở khóa, chọn Trust nếu được hỏi.
3. Mở Sideloadly, chọn thiết bị, kéo AURA-plus-1.2-unsigned.ipa vào app. Dùng Apple Account cá nhân trong công cụ ký trên máy của bạn. Không gửi mật khẩu hoặc mã xác minh cho ChatGPT, và không đưa lên GitHub.
4. Bấm Start. Trên iPhone, nếu được yêu cầu, tin cậy hồ sơ nhà phát triển và bật Developer Mode trong Settings > Privacy & Security. Mở AURA+, chọn Lịch nhiệm vụ > Bật thông báo nhiệm vụ. Thử chuông khi khóa màn hình.
5. Tài khoản miễn phí thường phải ký lại mỗi 7 ngày. Có thể thử bật auto-refresh của Sideloadly; cần máy tính có thể kết nối iPhone để ký lại. Không cần App Store. Đừng xóa app khi cập nhật nếu muốn bảo toàn dữ liệu; giữ cùng tài khoản và bundle ID, và xuất backup định kỳ.

## Hạn chế
- IPA trong artifact là **chưa ký**. Sideloadly mới ký theo thiết bị/Apple Account.
- Chuông notification chịu quyền và chế độ im lặng/Tập trung của iOS, không phải Critical Alert.
- Sau khi app native hoạt động, xóa/tắt lịch AURA+ cũ đã nhập vào Calendar để không nhận nhắc hai lần.
- Đọc README.md để chuyển dữ liệu từ bản PWA. Dự án được kiểm tra cấu trúc và JavaScript ở Linux, chưa xác nhận build Xcode hay thử thật trên iPhone.

### Chuông ưu tiên Black T
Native 1.2 dùng chuông riêng 20 giây cho Quay Video. Trước khi build Xcode thủ công, chạy `python3 scripts/make-priority-alarm.py`; GitHub Actions tự thực hiện. Bản OTA r5 tương thích 1.1 (nội dung ưu tiên, âm báo thường); để nghe chuông riêng khi đóng app, cài IPA 1.2.
