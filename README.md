# Charmpion

Ứng dụng bán charm Android bằng Flutter + GetX và REST API Express + MySQL 8. Workspace chia thành `frontend/` và `backend/`.

Giao diện dùng bảng màu SEA `#4295CB`, HEAVEN `#97BBDF`, CLEAN `#FEF6F3`, BLUSH `#FFA9B5`, LIPS `#DF5E67`. Charm Studio cho tạo vòng tay, móc khóa, ốp điện thoại, kẹp tóc, dây túi và vòng cổ; bản phối được lưu cục bộ để xem và sửa lại.

## Yêu cầu cài trên máy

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

Cloudinary upload và FCM cần credentials/cấu hình riêng, nên luồng upload ảnh và push notification chưa bật. App lưu lựa chọn VietQR và hỗ trợ admin xác nhận thủ công sau khi đã nhận tiền. Tạo mã QR vẫn cần tích hợp tài khoản ngân hàng. 3D WebView/Three.js để dành cho tuần 4 như yêu cầu. Cấu hình Firebase Android (`google-services.json`) cần lấy từ Firebase project của bạn.
