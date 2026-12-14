/// Addresses of the two halves of Charmpion, set when building:
/// `--dart-define=ADMIN_URL=https://quantri.ten-mien.vn` for the shop app and
/// `--dart-define=SHOP_URL=https://ten-mien.vn` for the admin web app.
/// Left empty, the links between them are hidden.
const adminUrl = String.fromEnvironment('ADMIN_URL');
const shopUrl = String.fromEnvironment('SHOP_URL');
