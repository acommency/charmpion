# Charmpion

Ứng dụng bán charm Android bằng Flutter + GetX và REST API Express + MySQL 8. Workspace chia thành `frontend/` và `backend/`.

Giao diện dùng bảng màu SEA `#4295CB`, HEAVEN `#97BBDF`, CLEAN `#FEF6F3`, BLUSH `#FFA9B5`, LIPS `#DF5E67`. Charm Studio cho tạo vòng tay, móc khóa, ốp điện thoại, kẹp tóc, dây túi và vòng cổ; bản phối được lưu cục bộ để xem và sửa lại.

## Mở app Android bằng giả lập trên máy đã được thiết lập

Nhấp đúp `start-charmpion-android.cmd`. Tệp này khởi động MySQL và API, mở thiết bị Android giả lập **Charmpion**, cài APK và mở app. Không cần cắm điện thoại thật. Giả lập dùng API tại `http://10.0.2.2:3000/api/v1`.

Nếu đã cài thiết bị **Charmpion_Google**, tệp mở nhanh ưu tiên thiết bị này để dùng đăng nhập Google. Thiết bị Charmpion cũ và dữ liệu của nó vẫn được giữ lại. Có thể chọn thiết bị cũ bằng `start-charmpion-android.cmd -AvdName Charmpion`.

Sau khi sửa code, chạy `start-charmpion-android.cmd -Rebuild` để biên dịch và cài lại app. Bộ SDK Android, Java, dữ liệu giả lập và log nằm trong `.local/` của máy đã thiết lập.

## Mở bản web trên máy đã được thiết lập

Nhấp đúp `start-charmpion.cmd` trong thư mục dự án. Tệp này khởi động MySQL portable, API và giao diện web, rồi mở **http://localhost:8080** trong trình duyệt. Bộ công cụ, dữ liệu và log được lưu tại `.local/`; cấu hình riêng nằm trong `.env` và `backend/.env`.

Sau khi sửa code Flutter, biên dịch lại bằng PowerShell tại thư mục gốc:

```powershell
.\start-charmpion.cmd -Rebuild
```

Phần mở nhanh dùng bộ công cụ local đã cài trên máy này. Khi chuyển sang máy mới, cần thiết lập lại môi trường theo các bước bên dưới.

## Chức năng mua hàng và tài khoản

- Chạm vào sản phẩm để xem ảnh, mô tả, giá và tồn kho; chọn số lượng trước khi thêm giỏ.
- Giỏ hàng lưu trên thiết bị và đồng bộ theo tài khoản khi đăng nhập (thiết kế Charm Studio chỉ lưu trên thiết bị). Thanh toán dùng giá và tồn kho trên máy chủ, có voucher và chống tạo đơn trùng khi thử lại.
- **Tài khoản** có hồ sơ, số điện thoại, nhiều địa chỉ giao hàng, địa chỉ mặc định, mật khẩu và liên kết Google.
- **Đơn hàng & lịch sử mua hàng** hiển thị tiến trình xử lý, thanh toán, người nhận, mã vận đơn; khách có thể hủy đơn chờ xác nhận chưa thanh toán và xác nhận đã nhận đơn đang giao.
- Admin cập nhật trạng thái đơn và nhập đơn vị vận chuyển/mã vận đơn trong chi tiết đơn. App khách tải lại tiến trình định kỳ khi đang mở trang đơn. Chưa kết nối API theo dõi tự động của hãng vận chuyển.
- Mẫu voucher trong database local: `WELCOME10` giảm 10%, tối đa 30.000đ, đơn từ 99.000đ; `CHARM20K` giảm 20.000đ, đơn từ 199.000đ. Mỗi mã dùng một lần mỗi tài khoản, đơn hủy không giữ lượt sử dụng.

- Trang chủ có banner do admin quản lý, lọc theo danh mục, mức giá và sắp xếp (mới nhất, bán chạy, giá, đánh giá). Thẻ sản phẩm hiện điểm đánh giá và số đã bán.
- **Sản phẩm yêu thích**: chạm biểu tượng trái tim ở thẻ hoặc trang sản phẩm; danh sách nằm trong Tài khoản.
- **Đánh giá**: chỉ khách đã nhận hàng mới viết được, mỗi người một đánh giá cho mỗi sản phẩm (gửi lại là sửa). Viết từ trang sản phẩm hoặc chi tiết đơn đã hoàn tất.
- **Charm Studio** có nút Thêm vào giỏ; giá bản phối do máy chủ tính lại khi thanh toán.
- **Thông báo trong app** (biểu tượng chuông) khi đặt hàng, đổi trạng thái, có mã vận đơn hoặc thanh toán thành công. App kiểm tra thông báo mới mỗi phút khi đang mở.
- **Quên mật khẩu**: gửi mã 6 số qua email, hiệu lực 15 phút, sai 5 lần phải xin mã mới. Cần cấu hình SMTP bên dưới; khi chưa cấu hình và không chạy production, mã được in ra log backend để thử.
- Đăng nhập sai quá 10 lần trong 15 phút cho cùng email sẽ bị tạm chặn.
- Admin có thêm: **Danh mục**, **Banner**, **Voucher**, **Khách hàng** (khóa tài khoản, cấp/gỡ quyền quản trị, có hiệu lực ngay) và **Đánh giá** (gỡ đánh giá vi phạm). Mọi thay đổi được ghi vào `admin_audit_logs`. Admin hủy đơn QR chưa thanh toán sẽ hủy luôn link payOS.

### Gửi email (quên mật khẩu)

Thêm vào `backend/.env`: `SMTP_HOST`, `SMTP_PORT` (587 hoặc 465), `SMTP_USER`, `SMTP_PASS`, `MAIL_FROM` (ví dụ `Charmpion <no-reply@ten-mien.vn>`), rồi khởi động lại backend.

### Chuẩn bị bản phát hành Android

- Bản release chỉ cho phép HTTPS, nên build với `--dart-define=API_URL=https://ten-mien-api/api/v1`.
- Tạo upload keystore và file `frontend/android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`; file này không được commit). Thiếu file thì bản release vẫn ký bằng key debug và không đưa lên Google Play được.
- Đổi applicationId khi build: `flutter build appbundle -PcharmpionApplicationId=vn.tencuahang.charmpion ...`. Đăng nhập Google cần tạo thêm Android OAuth client cho applicationId mới và SHA-1 của keystore.

### Bật thanh toán thật bằng payOS

Tạo tài khoản và kênh thanh toán, liên kết ngân hàng trên [payOS](https://my.payos.vn). Điền vào `backend/.env` trên máy chủ; giữ các khóa ở backend:

```dotenv
PAYOS_CLIENT_ID=
PAYOS_API_KEY=
PAYOS_CHECKSUM_KEY=
PUBLIC_BASE_URL=https://dia-chi-https-public-cua-backend
```

`PUBLIC_BASE_URL` là địa chỉ HTTPS công khai của cổng nhận thanh toán, không có `/api/v1` ở cuối. payOS phải gọi được cổng này từ Internet; `localhost` và `10.0.2.2` chỉ dùng để chạy local.

Khi demo local, chạy `npm run start:webhook-gateway` tại thư mục `backend` để mở gateway trên `127.0.0.1:3001`, rồi chạy lệnh sau từ thư mục gốc trong terminal khác:

```powershell
.\.local\cloudflared\cloudflared.exe --no-autoupdate tunnel --url http://127.0.0.1:3001 --protocol http2
```

Gateway chỉ nhận `POST /api/v1/payments/payos/webhook`, có health check và trang kết quả thanh toán tĩnh. Gateway chuyển webhook vào bộ kiểm tra chữ ký của backend và chỉ trả trạng thái thành công/thất bại; không chuyển tiếp nội dung hay headers riêng tư của backend. Các API tài khoản, đơn hàng và sản phẩm không được công khai qua gateway. App Android tiếp tục gọi API local cổng 3000. Lưu URL `https://....trycloudflare.com` được in ra vào `PUBLIC_BASE_URL`. Tunnel phải còn chạy để nhận webhook; khi URL đổi, cập nhật `.env`, khởi động lại backend và đăng ký webhook lại.

Khởi động lại backend sau khi cấu hình. Từ thư mục `backend`, chạy `npm run payos:webhook`, hoặc đăng ký đường dẫn sau trong kênh payOS:

```text
https://dia-chi-backend/api/v1/payments/payos/webhook
```

App sẽ bật lựa chọn chuyển khoản khi backend đủ cấu hình. Mỗi đơn có một mã thanh toán ổn định để thử lại an toàn. Trang thanh toán có QR, số tài khoản/nội dung, liên kết payOS và tự kiểm tra trạng thái. Máy chủ kiểm tra chữ ký webhook bằng SDK chính thức, đối chiếu mã đơn, mã thanh toán và số tiền qua API payOS; chỉ xác nhận khi nhận đủ tiền. Mở trang return hoặc bấm kiểm tra trong app không tự đánh dấu đã trả tiền. COD vẫn chờ thu tiền và admin xác nhận thu COD.

Không có giao dịch thật nào được tạo trong bộ kiểm thử. Các kiểm thử dùng database riêng và API payOS được thay bằng dữ liệu thử, nhưng vẫn kiểm tra chữ ký bằng SDK. Khi đưa vào sử dụng, cần thử một giao dịch thật có kiểm soát sau khi chủ cửa hàng hoàn tất thiết lập payOS. Tham khảo [API payOS](https://payos.vn/docs/api/) và [SDK Node chính thức](https://github.com/payOSHQ/payos-lib-node).

### Bật đăng nhập và liên kết Gmail/Google

1. Tạo OAuth consent screen trong Google Cloud, cấu hình người dùng thử nếu ứng dụng còn ở chế độ Testing.
2. Tạo OAuth Client loại **Web application**. Đặt Client ID này vào `GOOGLE_WEB_CLIENT_ID` của `backend/.env`. Không cần đưa client secret vào app.
3. Tạo OAuth Client loại **Android** với package hiện tại `com.example.charmpion` và SHA-1 của chứng chỉ ký APK đang dùng. Có thể xem SHA-1 bằng Gradle `signingReport` với JDK 21. Khi dùng chứng chỉ release, phải đăng ký SHA-1 của chứng chỉ release tương ứng.
4. Khởi động lại backend. App lấy Web Client ID từ `/api/v1/config`, gọi Google Sign-In rồi gửi ID token tới backend để kiểm tra chữ ký, audience và email đã xác minh. Không cần biên dịch lại app chỉ để thay Web Client ID.
5. Dùng điện thoại/giả lập có Google Play Services để thử đăng nhập. Thiết bị **Charmpion_Google** dùng ảnh Android 35 Google Play; thiết bị **Charmpion** cũ dùng AOSP và không hỗ trợ đăng nhập Google. Trên giả lập Google, tự nhập Gmail, mật khẩu và xác minh hai bước trong màn hình đăng nhập của Google.

SHA-1 của bản debug trên máy đã thiết lập: `C1:52:83:3F:00:01:7B:53:97:F5:3C:54:74:AF:B8:57:55:15:24:B2`. Kiểm tra lại chứng chỉ hiện tại bằng lệnh PowerShell tại thư mục gốc:

```powershell
.\.local\jdk21\bin\keytool.exe -list -v -keystore .local\android-user\debug.keystore -alias androiddebugkey -storepass android
```

Nếu email đã có tài khoản mật khẩu, đăng nhập bằng mật khẩu rồi vào **Tài khoản → Thông tin cá nhân → Liên kết Google**. App không tự gộp tài khoản theo email. Trước khi hủy Google, tài khoản phải có mật khẩu và xác nhận đúng mật khẩu hiện tại. Hướng dẫn gốc: [google_sign_in](https://pub.dev/packages/google_sign_in) và [xác minh ID token trên backend](https://developers.google.com/identity/sign-in/android/backend-auth).

### Database và kiểm tra

Backend tự chạy migration bổ sung khi khởi động, giữ dữ liệu cũ. Có thể chạy riêng bằng `npm run db:migrate`. Không chạy lại `schema.sql` trên database đang có dữ liệu.

`cd backend; npm test` chạy kiểm thử trên database `charmpion_test_<pid>` riêng rồi xóa database thử này; tài khoản MySQL dùng kiểm thử cần quyền tạo/xóa database. Flutter kiểm tra bằng `flutter analyze`; biên dịch và mở lại Android bằng `start-charmpion-android.cmd -Rebuild`.

Trên máy đã thiết lập hiện tại, cache Gradle, thư mục build, dữ liệu giả lập, ảnh Google Play và bộ đệm cài SDK dùng junction sang `E:\Charmpion-dev` để tránh đầy ổ C. Cần giữ ổ E khả dụng khi chạy/biên dịch trên máy này.

## Cài đặt môi trường

- Node.js LTS
- Flutter stable / Dart 3, Android Studio, Android SDK và Android Emulator hoặc điện thoại Android bật USB debugging
- Docker Desktop (dùng chạy MySQL nhanh) **hoặc** MySQL 8 cài riêng

## Khởi động database

Tạo tệp cấu hình local từ các tệp mẫu:

```powershell
Copy-Item .env.example .env
Copy-Item backend/.env.example backend/.env
```

Đặt cùng một giá trị `DB_PASSWORD` trong hai tệp `.env`. Nếu đã có MySQL và dữ liệu của dự án, dùng mật khẩu hiện tại. Đặt khóa ngẫu nhiên riêng cho `JWT_SECRET` trong `backend/.env`.

Mở Docker Desktop và khởi động MySQL từ thư mục gốc:

```powershell
docker compose up -d mysql
```

Lần đầu chạy, MySQL tự nạp schema 25 bảng và catalog mẫu. Cấu hình mặc định dùng user `root`, database `charmpion` và host port `3307`. Docker chỉ nạp file SQL khởi tạo khi volume chưa có dữ liệu.

## Chạy backend

```powershell
cd backend
npm ci
npm run dev
```

API: `http://localhost:3000/api/v1`; kiểm tra nhanh `GET /health`. Tạo tài khoản khách qua `/auth/register`; để cấp admin cho tài khoản dev, đăng ký trước rồi chạy SQL `UPDATE users SET role='admin' WHERE email='email-cua-ban';`. API quản trị dashboard và tạo sản phẩm đã kiểm tra vai trò admin.

## Tạo và chạy app Android

Trong terminal mới:

```powershell
cd frontend
flutter pub get
flutter run
```

Mở emulator Android trong Device Manager trước khi chạy `flutter run`. Dùng `flutter build apk --debug` để xuất APK tại `frontend/build/app/outputs/flutter-apk/app-debug.apk`. Emulator truy cập API qua `10.0.2.2:3000`. Với điện thoại thật cùng mạng, chạy Flutter với `--dart-define=API_URL=http://IP-MAY-CHAY-BACKEND:3000/api/v1`. Bạn có thể dùng URL ngrok khi demo khác mạng.

## Đã có trong source

- Trang khám phá sản phẩm, tìm kiếm qua API, ảnh cache, giỏ hàng cục bộ, đăng ký/đăng nhập JWT và tạo đơn COD hoặc chọn VietQR.
- Charm Builder 2D bằng widget Flutter, lưu bản nháp trên thiết bị khi chưa đăng nhập.
- Danh mục bán hàng có các mẫu vòng tay, móc khóa, ốp điện thoại, kẹp tóc, dây túi và vòng cổ; `backend/sql/catalog_seed.sql` dùng để thêm bộ catalog này cho database đã khởi tạo trước.
- Tài khoản có vai trò `admin` sẽ mở dashboard khi đăng nhập. Vào **Sản phẩm** để thêm, sửa giá/tồn kho, cập nhật đường dẫn ảnh hoặc ẩn mẫu. Vào **Đơn hàng** để lọc theo trạng thái, xem chi tiết, xử lý đơn và xác nhận khoản tiền đã nhận. Hủy đơn chưa thanh toán sẽ trả sản phẩm về tồn kho.
- API sản phẩm, danh mục, tài khoản, tạo đơn với transaction/khóa tồn kho và dữ liệu dashboard admin.
- Thư viện Flutter theo stack đã yêu cầu; Express, mysql2, Zod, bcrypt, JWT, Cloudinary, multer và Firebase Admin trong backend.

Cloudinary upload và FCM cần credentials/cấu hình riêng, nên upload ảnh và push notification chưa bật. Thanh toán QR đã tích hợp payOS, chỉ xác nhận tự động từ thông tin nhận tiền đã được kiểm tra; cần cấu hình kênh payOS và webhook HTTPS theo phần hướng dẫn trên. Liên kết Google cần OAuth Client ID và chứng chỉ Android. Charm Builder hiện dùng giao diện 2D.
