import 'package:get/get.dart';
import '../../features/home/home_page.dart';
import '../../features/auth/login_page.dart';
import '../../features/builder/charm_builder_page.dart';
import '../../features/cart/checkout_page.dart';
import '../../features/admin/admin_page.dart';
import '../../features/builder/saved_designs_page.dart';

class AppPages {
  static final pages = <GetPage>[
    GetPage(name: '/', page: () => const HomePage()),
    GetPage(name: '/login', page: () => const LoginPage()),
    GetPage(name: '/builder', page: () => const CharmBuilderPage()),
    GetPage(name: '/checkout', page: () => const CheckoutPage()),
    GetPage(name: '/admin', page: () => const AdminPage()),
    GetPage(name: '/saved-designs', page: () => const SavedDesignsPage()),
  ];
}
