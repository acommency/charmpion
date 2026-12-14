import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'features/admin/admin_app.dart';

/// Entry point of the admin web app:
/// `flutter build web -t lib/main_admin.dart -o build/web_admin`.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await GetStorage.init();
  runApp(const CharmpionAdminApp());
}
