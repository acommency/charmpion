# Charmpion

Ứng dụng bán charm Android bằng Flutter + GetX và REST API Express + MySQL 8. Workspace chia thành `frontend/` và `backend/`.

Giao diện dùng bảng màu SEA `#4295CB`, HEAVEN `#97BBDF`, CLEAN `#FEF6F3` (nền), BLUSH `#FFA9B5`, LIPS `#DF5E67` (tim yêu thích, số thông báo). Nút và tiêu đề dùng bản đậm của SEA `#205B81`, giá và chữ báo lỗi dùng bản đậm của LIPS `#AA394D` cho dễ đọc. Bảng màu nằm ở `frontend/lib/app/theme/charmpion_theme.dart`. Charm Studio cho tạo vòng tay, móc khóa, ốp điện thoại, kẹp tóc, dây túi và vòng cổ; bản phối được lưu cục bộ để xem và sửa lại.

## Mở app Android bằng giả lập trên máy đã được thiết lập

Nhấp đúp `start-charmpion-android.cmd`. Tệp này khởi động MySQL và API, mở thiết bị Android giả lập **Charmpion**, cài APK và mở app. Không cần cắm điện thoại thật. Giả lập dùng API tại `http://10.0.2.2:3000/api/v1`.

Nếu đã cài thiết bị **Charmpion_Google**, tệp mở nhanh ưu tiên thiết bị này để dùng đăng nhập Google. Thiết bị Charmpion cũ và dữ liệu của nó vẫn được giữ lại. Có thể chọn thiết bị cũ bằng `start-charmpion-android.cmd -AvdName Charmpion`.

Sau khi sửa code, chạy `start-charmpion-android.cmd -Rebuild` để biên dịch và cài lại app. Bộ SDK Android, Java, dữ liệu giả lập và log nằm trong `.local/` của máy đã thiết lập.

## Mở bản web trên máy đã được thiết lập

Nhấp đúp `start-charmpion.cmd` trong thư mục dự án. Tệp này khởi động MySQL portable, API và giao diện web, rồi mở **http://localhost:8080** trong trình duyệt. Bộ công cụ, dữ liệu và log được lưu tại `.local/`; cấu hình riêng nằm trong `.env` và `backend/.env`.

Sau khi sửa code Flutter, biên dịch lại bằng PowerShell tại thư mục gốc (script build web với `--no-tree-shake-icons` vì Windows Smart App Control trên máy này chặn công cụ `font-subset.exe` của Flutter; tự chạy `flutter build web`/`flutter build apk --release` cũng cần thêm cờ này, nếu không sẽ báo "An Application Control policy has blocked this file"):

```powershell
.\start-charmpion.cmd -Rebuild
```

## Trang quản trị (web riêng)

Phần quản trị cửa hàng là một **web app riêng**, không nằm trong app khách. Cả hai dùng chung một dự án Flutter nhưng có điểm khởi động khác nhau: app khách `frontend/lib/main.dart`, quản trị `frontend/lib/main_admin.dart`. Nhờ vậy app trên điện thoại khách không chứa màn hình quản trị và các thư viện chỉ admin dùng (xử lý ảnh, đọc Excel/ZIP, biểu đồ).

- Nhấp đúp `start-charmpion-admin.cmd` để mở **http://localhost:8081**. `start-charmpion.cmd` cũng bật trang này (cửa hàng ở cổng 8080).
- Chỉ tài khoản có vai trò `admin` vào được; tài khoản khách bị từ chối. Không có đăng ký trên trang quản trị: admin cấp quyền cho tài khoản có sẵn trong mục **Khách hàng**. Có **Quên mật khẩu**.
- Mở được bằng trình duyệt điện thoại, nên vẫn chụp ảnh charm/dây trực tiếp bằng điện thoại được.
- Trong app khách, tài khoản admin thấy mục **Quản lý cửa hàng** ở trang Tài khoản; mục này mở trang quản trị trên trình duyệt. Trên trang quản trị, nút hình cửa hàng mở trang khách.
- Địa chỉ giữa hai bên đặt lúc build: app khách `--dart-define=ADMIN_URL=https://quantri.ten-mien.vn`, trang quản trị `--dart-define=SHOP_URL=https://ten-mien.vn`. Để trống thì nút liên kết được ẩn.
- Build tay trang quản trị: `flutter build web --no-tree-shake-icons -t lib/main_admin.dart -o build/web_admin --dart-define=API_URL=https://ten-mien-api/api/v1`. Khi đưa lên máy chủ, đặt `CLIENT_ORIGIN` trong `backend/.env` gồm cả địa chỉ trang khách và trang quản trị.

Phần mở nhanh dùng bộ công cụ local đã cài trên máy này. Khi chuyển sang máy mới, cần thiết lập lại môi trường theo các bước bên dưới.

## Chức năng mua hàng và tài khoản

- **Logo Charmpion** ở đầu trang chủ, trang đăng nhập, icon app Android (adaptive icon nền HEAVEN `#97BBDF`), màn hình chờ và favicon web. Ảnh nằm ở `frontend/assets/brand/` (`logo.png`, `logo_mark.png`, `logo_wordmark.png`), icon Android ở `frontend/android/app/src/main/res/mipmap-*`, icon web ở `frontend/web/`.
- Chạm vào sản phẩm để xem ảnh, mô tả, giá và tồn kho; chọn số lượng trước khi thêm giỏ.
- Giỏ hàng lưu trên thiết bị và đồng bộ theo tài khoản khi đăng nhập (thiết kế Charm Studio chỉ lưu trên thiết bị). Thanh toán dùng giá và tồn kho trên máy chủ, có voucher và chống tạo đơn trùng khi thử lại.
- **Tài khoản** là trang hồ sơ: ảnh đại diện, tên, email, ngày tham gia; số đơn, số tiền đã chi, số sản phẩm yêu thích; hàng **Đơn mua** (Chờ xác nhận, Đang chuẩn bị, Đang giao, Chờ đánh giá) có số đếm, chạm để mở danh sách đơn đã lọc sẵn. **Hồ sơ cá nhân** sửa ảnh đại diện (chọn ảnh hoặc chụp, tối đa 5 MB, app thu về 512px; ảnh cũ bị xóa khỏi máy chủ), họ tên, số điện thoại, ngày sinh, giới tính và liên kết Google. Ngoài ra có nhiều địa chỉ giao hàng, địa chỉ mặc định và mật khẩu. Ảnh tự tải lên được giữ khi liên kết/hủy liên kết Google. Ảnh đại diện hiện cạnh tên trong đánh giá sản phẩm. API: `GET /me/summary`, `POST`/`DELETE /me/avatar`; `GET /orders?status=preparing` lấy đơn đã xác nhận và đang đóng gói.
- Các thành phần Material (lịch chọn ngày, menu sao chép/dán, chú thích nút) hiển thị tiếng Việt.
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
- **Xóa tài khoản** (cuối trang Tài khoản, Google Play yêu cầu): khách nhập mật khẩu (tài khoản chỉ dùng Google thì đăng nhập Google lại) để xác nhận. Họ tên, email, số điện thoại, địa chỉ, giỏ hàng, yêu thích, đánh giá và thông báo bị xóa; đơn hàng cũ được giữ để đối soát và hiện là "Tài khoản đã xóa" trong mục Khách hàng của admin. Không xóa được khi còn đơn đang xử lý; tài khoản quản trị không tự xóa được. Email được dùng lại để đăng ký mới. API: `POST /me/delete`.
- Admin có thêm: **Danh mục**, **Banner**, **Voucher**, **Khách hàng** (khóa tài khoản, cấp/gỡ quyền quản trị, có hiệu lực ngay) và **Đánh giá** (gỡ đánh giá vi phạm). Mọi thay đổi được ghi vào `admin_audit_logs`. Admin hủy đơn QR chưa thanh toán sẽ hủy luôn link payOS.
- **Ảnh sản phẩm và banner**: admin bấm **Chọn ảnh từ máy** để tải ảnh JPG, PNG hoặc WebP (tối đa 5 MB, app tự thu nhỏ còn 1600px) hoặc vẫn dán đường dẫn ảnh. Mỗi sản phẩm có ảnh chính và tối đa 8 ảnh khác. Ảnh lưu trên máy chủ API tại `backend/uploads/` (đổi bằng `UPLOAD_DIR` trong `backend/.env`); thư mục này không được commit, cần sao lưu cùng database khi chuyển máy chủ.
- **Phí vận chuyển**: admin đặt trong **Phí vận chuyển** (phí mỗi đơn và mức miễn phí theo tiền hàng trước voucher). Mặc định 0đ, tức miễn phí. Thanh toán hiện phí và số tiền cần mua thêm để được miễn phí; đơn đã đặt giữ phí lúc đặt.
- **Mua lại**: đơn đã hoàn tất hoặc đã hủy có nút Mua lại, thêm lại các món vào giỏ theo giá và tồn kho hiện tại; món đã ngừng bán hoặc hết hàng được báo lại.
- Trang tổng quan admin có danh sách **Sắp hết hàng** (còn 5 trở xuống), chạm để sửa tồn kho; số đơn hôm nay, doanh thu tháng này và biểu đồ cột 6 tháng. Ngày/tháng tính theo giờ cửa hàng (`SHOP_UTC_OFFSET_MINUTES`, mặc định 420 = UTC+7).
- **Đơn hàng (admin)**: tìm theo mã đơn, tên, số điện thoại hoặc email khách. Chi tiết đơn có ảnh từng món, danh sách charm theo thứ tự của thiết kế Charm Studio, bảng tiền hàng/voucher/phí ship, nút gọi khách và sao chép địa chỉ, lịch sử xử lý kèm ghi chú và người thao tác.
- **Charm Studio (admin)**: thêm, sửa, ẩn charm khách dùng để tự thiết kế; giá cộng thêm, tồn kho (để trống = không giới hạn) và thứ tự hiển thị. Charm đang hiển thị xuất hiện ngay trong Charm Studio của khách. Mỗi charm có **kiểu gắn**: *treo* (lủng lẳng dưới dây bằng khoen bạc, như mặt dây chuyền) hoặc *xỏ* (nằm trên dây và xoay theo dây, như hạt cườm), và **cỡ** so với charm khác (50–200%), và **Dùng cho** những mẫu nào (VD hạt xỏ dây: Vòng tay, Dây đeo; charm dán: Kẹp tóc). Khách chỉ thấy charm hợp với mẫu đang thiết kế; máy chủ cũng từ chối bản phối gắn charm sai mẫu. Một số ảnh charm được cắt từ ảnh chụp có giấy phép Creative Commons (CC0, CC BY, CC BY-SA); danh sách tác giả nằm ở `frontend/assets/credits/charm_photos.json` và hiện trong app ở **Charm Studio → nút ⓘ Nguồn ảnh charm** (giấy phép CC BY/BY-SA bắt buộc ghi nguồn; ảnh cắt từ ảnh BY-SA cũng mang giấy phép BY-SA). Khi thêm ảnh lấy từ nơi khác, nhớ bổ sung vào danh sách này. Charm có thể xếp vào **Nhóm** (Hạt chữ, Ngọc trai & pha lê, Mặt treo…); khi có từ 2 nhóm, Charm Studio hiện thanh lọc theo nhóm.
- **Dây & phôi (admin)**: ảnh thật của dây, vòng, móc khách gắn charm lên. Chụp dây đặt trên giấy trắng, chụp thẳng từ trên xuống; app tự tách nền (kể cả phần nền lọt trong lòng vòng tay) rồi tải lên. Sau đó chạm lần lượt dọc theo sợi dây trên ảnh để đánh dấu chỗ gắn charm (vòng tay chụp nằm tròn thì chạm quanh cả vòng và bật **Vòng kín**), chọn cách xếp **Rải đều** (hạt cách đều trên cả đoạn, như vòng dây rút thắt nút) hoặc **Dồn ở giữa** (như mặt charm trên lắc tay), chỉnh **Cỡ charm** (tính theo cạnh dài của ảnh) và bấm **Xem như khách** để thử với charm thật của shop. Mỗi dây có giá, tồn kho, số charm tối đa (1–20) và dùng cho một mẫu (vòng tay, móc khóa…). Khi shop đã có dây, Charm Studio và trang chủ chỉ hiện những mẫu có dây; nếu chưa có dây nào thì hiện mọi mẫu với hình vẽ minh họa như trước.
- **Charm Studio (khách)**: chọn mẫu → chọn dây → chạm charm để gắn. Charm xếp cạnh nhau ở mặt trước vòng (hoặc giữa dây), theo thứ tự đã chọn; chạm charm trên dây để dời trái/phải hoặc gỡ. Giá = giá dây + giá các charm, máy chủ tính lại khi thanh toán và trừ tồn kho cả dây lẫn charm. Chi tiết đơn (khách và admin) hiện ảnh bản phối trên dây thật để xưởng làm đúng thứ tự.
  - **Ảnh charm tự tách nền**: chụp charm trên giấy trắng hoặc một nền trơn, đủ sáng, ít bóng đổ. App xóa nền ngay trên máy (không gửi ảnh ra dịch vụ ngoài), cắt sát và đưa về ảnh PNG vuông 512px trong suốt, để charm "treo" trên vòng như thật. Nền phức tạp thì ảnh được cắt vuông và hiện dạng hạt tròn; admin có thể đổi giữa "Ảnh tách nền" và "Hạt tròn". Phần nền nằm kín bên trong charm (ví dụ lỗ khoen) được giữ lại để không làm thủng charm.
  - Đặt hàng trừ tồn kho charm, hủy đơn hoàn lại. Hết hàng thì khách không chọn được. Charm nên được ẩn thay vì xóa, để đơn và thiết kế cũ vẫn xem được.
  - Thiết kế đã lưu, giỏ hàng và đơn từ phiên bản app trước (lưu charm theo số thứ tự) vẫn dùng được: 9 charm ban đầu được chuyển vào database với vị trí cũ.
  - Chi tiết đơn (admin) hiện ảnh từng charm theo thứ tự để xưởng làm đúng.
- **Nhập / xuất từ file** (trong Charm Studio và Sản phẩm của admin): thêm hoặc sửa nhiều charm, sản phẩm một lần.
  - Đọc được Excel `.xlsx`/`.xlsm`, LibreOffice `.ods`, `.csv`/`.tsv`/`.txt` (CSV UTF-8, Google Sheets, Unicode Text của Excel), `.json` và `.zip` (bảng tính kèm ảnh). File `.xls` cũ cần lưu lại thành `.xlsx`. Dùng trang tính đầu tiên; dòng đầu là tiêu đề cột, không phân biệt hoa thường hay dấu, nhận cả tên tiếng Anh. Tối đa 500 dòng mỗi lần.
  - Ảnh: dán ảnh vào ô (Excel 365 "Đặt trong ô", WPS) hoặc để ảnh nằm trên dòng; ghi tên file ảnh rồi chọn kèm ảnh hoặc nén ZIP; hoặc dán đường dẫn `https://`. Ảnh charm được tự tách nền như khi thêm từng charm; ảnh sản phẩm được thu về tối đa 1600px.
  - Có mã (id) hoặc trùng tên thì cập nhật, còn lại thêm mới; cột không có trong file giữ nguyên giá trị cũ. Danh mục sản phẩm chưa có sẽ được tạo. Giá nhận `25000`, `25.000`, `25k`.
  - Luôn xem trước kết quả từng dòng (thêm mới, cập nhật, không đổi, lỗi kèm lý do) trước khi lưu; dòng lỗi được bỏ qua. Máy chủ kiểm tra lại toàn bộ trong một transaction: còn dòng lỗi thì không lưu dòng nào.
  - **Tải file mẫu** (có trang Hướng dẫn) và **Xuất danh sách** hiện có ra Excel để sửa rồi nhập lại. API: `POST /admin/charms/import`, `POST /admin/products/import` với `{rows, dry_run}`.
- **Banner**: chọn hành động khi bấm (Charm Studio, trang voucher, một danh mục hoặc một sản phẩm) từ danh sách. Đường dẫn ảnh dán vào phải là `https://` vì bản Android release không tải ảnh `http://`.

### Chạy sau reverse proxy và giới hạn truy cập

API giới hạn 1.000 request mỗi 15 phút cho mỗi địa chỉ IP (đổi bằng `API_RATE_LIMIT`); đăng nhập, đăng ký và quên mật khẩu có giới hạn riêng chặt hơn. Khi đặt API sau nginx, Cloudflare hoặc ngrok, đặt `TRUST_PROXY=1` (số proxy đứng trước API) trong `backend/.env`. Nếu không, mọi khách bị tính chung địa chỉ của proxy và cả cửa hàng có thể bị chặn cùng lúc.

### Skill cho Claude Code

`.claude/skills/` chứa 9 skill chính thức của nhóm Flutter/Dart (từ [flutter/agent-plugins](https://github.com/flutter/agent-plugins), giấy phép BSD, kèm file `LICENSE` trong từng thư mục): bố cục responsive, sửa lỗi layout, widget test, integration test, kiến trúc, phân tích tĩnh, sửa lỗi runtime, unit test và pattern matching. Claude Code tự dùng khi việc đang làm phù hợp.

### Gửi email (quên mật khẩu)

Thêm vào `backend/.env`: `SMTP_HOST`, `SMTP_PORT` (587 hoặc 465), `SMTP_USER`, `SMTP_PASS`, `MAIL_FROM` (ví dụ `Charmpion <no-reply@ten-mien.vn>`), rồi khởi động lại backend.

### Chuẩn bị bản phát hành Android

- Bản release chỉ cho phép HTTPS, nên build với `--dart-define=API_URL=https://ten-mien-api/api/v1` (thêm `--dart-define=ADMIN_URL=https://...` nếu muốn admin mở trang quản trị từ app).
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
- Tài khoản có vai trò `admin` dùng trang quản trị web riêng (xem **Trang quản trị**). Vào **Sản phẩm** để thêm, sửa giá/tồn kho, cập nhật đường dẫn ảnh hoặc ẩn mẫu. Vào **Đơn hàng** để lọc theo trạng thái, xem chi tiết, xử lý đơn và xác nhận khoản tiền đã nhận. Hủy đơn chưa thanh toán sẽ trả sản phẩm về tồn kho.
- API sản phẩm, danh mục, tài khoản, tạo đơn với transaction/khóa tồn kho và dữ liệu dashboard admin.
- Thư viện Flutter theo stack đã yêu cầu; Express, mysql2, Zod, bcrypt, JWT, Cloudinary, multer và Firebase Admin trong backend.

Cloudinary upload và FCM cần credentials/cấu hình riêng, nên upload ảnh và push notification chưa bật. Thanh toán QR đã tích hợp payOS, chỉ xác nhận tự động từ thông tin nhận tiền đã được kiểm tra; cần cấu hình kênh payOS và webhook HTTPS theo phần hướng dẫn trên. Liên kết Google cần OAuth Client ID và chứng chỉ Android. Charm Builder hiện dùng giao diện 2D.
