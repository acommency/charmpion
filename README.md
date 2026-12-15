# Charmpion

Ứng dụng bán charm: app Android/web bằng Flutter + GetX, API bằng Express + MySQL 8.

- `backend/`: REST API (Node.js)
- `frontend/`: app khách (`lib/main.dart`) và trang quản trị web (`lib/main_admin.dart`)

## Yêu cầu

- Node.js 20 trở lên
- Flutter stable (Dart 3), Android Studio và Android SDK (giả lập hoặc điện thoại bật USB debugging)
- Docker Desktop, hoặc MySQL 8 cài riêng

## Cài đặt

**1. Tạo file cấu hình**

```powershell
Copy-Item .env.example .env
Copy-Item backend/.env.example backend/.env
```

Đặt cùng một `DB_PASSWORD` ở cả hai file, và một chuỗi ngẫu nhiên dài cho `JWT_SECRET` trong `backend/.env`.

**2. Chạy database**

```powershell
docker compose up -d mysql
```

Lần chạy đầu, MySQL tự tạo bảng và dữ liệu mẫu (database `charmpion`, cổng `3307`).

**3. Chạy backend**

```powershell
cd backend
npm ci
npm run dev
```

API chạy tại `http://localhost:3000/api/v1`.

**4. Chạy app**

```powershell
cd frontend
flutter pub get
flutter run
```

Giả lập Android gọi API qua `10.0.2.2:3000`. Với điện thoại thật, thêm `--dart-define=API_URL=http://IP-MAY-TINH:3000/api/v1`.

Trang quản trị: `flutter run -d chrome -t lib/main_admin.dart`. Để có tài khoản admin, đăng ký trong app rồi chạy SQL:

```sql
UPDATE users SET role='admin' WHERE email='email-cua-ban';
```

## Tùy chọn

Điền thêm vào `backend/.env` rồi khởi động lại backend:

- Email quên mật khẩu: `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `MAIL_FROM`
- Thanh toán payOS: `PAYOS_CLIENT_ID`, `PAYOS_API_KEY`, `PAYOS_CHECKSUM_KEY`, `PUBLIC_BASE_URL`
- Đăng nhập Google: `GOOGLE_WEB_CLIENT_ID`

## Kiểm thử

```powershell
cd backend; npm test
cd frontend; flutter analyze
```
