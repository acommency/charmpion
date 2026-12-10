import 'package:get/get.dart';
import '../../features/home/home_page.dart';
import '../../features/auth/login_page.dart';
import '../../features/auth/forgot_password_page.dart';
import '../../features/builder/charm_builder_page.dart';
import '../../features/cart/checkout_page.dart';
import '../../features/admin/admin_page.dart';
import '../../features/builder/saved_designs_page.dart';
import '../../features/shop/product_page.dart';
import '../../features/cart/cart_page.dart';
import '../../features/account/account_page.dart';
import '../../features/account/addresses_page.dart';
import '../../features/account/vouchers_page.dart';
import '../../features/account/wishlist_page.dart';
import '../../features/account/notifications_page.dart';
import '../../features/orders/orders_page.dart';
import '../../features/orders/payment_page.dart';

class AppPages {
  static final pages = <GetPage>[
    GetPage(name: '/', page: () => const HomePage()),
    GetPage(name: '/login', page: () => const LoginPage()),
    GetPage(
        name: '/forgot-password', page: () => const ForgotPasswordPage()),
    GetPage(name: '/builder', page: () => const CharmBuilderPage()),
    GetPage(name: '/checkout', page: () => const CheckoutPage()),
    GetPage(name: '/admin', page: () => const AdminPage()),
    GetPage(name: '/saved-designs', page: () => const SavedDesignsPage()),
    GetPage(name: '/products/:id', page: () => const ProductPage()),
    GetPage(name: '/cart', page: () => const CartPage()),
    GetPage(name: '/account', page: () => const AccountPage()),
    GetPage(name: '/profile', page: () => const ProfilePage()),
    GetPage(name: '/password', page: () => const PasswordPage()),
    GetPage(name: '/addresses', page: () => const AddressesPage()),
    GetPage(name: '/vouchers', page: () => const VouchersPage()),
    GetPage(name: '/wishlist', page: () => const WishlistPage()),
    GetPage(name: '/notifications', page: () => const NotificationsPage()),
    GetPage(name: '/orders', page: () => const OrdersPage()),
    GetPage(name: '/orders/:id', page: () => const OrderDetailPage()),
    GetPage(name: '/payment/:id', page: () => const PaymentPage()),
  ];
}
