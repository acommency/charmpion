import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';
import 'data/api_service.dart';
import 'data/cart_service.dart';
import 'data/wishlist_service.dart';
import 'data/notification_service.dart';
import 'routes/pages.dart';
import 'theme/charmpion_theme.dart';

class CharmpionApp extends StatelessWidget {
  const CharmpionApp({super.key});
  @override
  Widget build(BuildContext context) => GetMaterialApp(
        title: 'Charmpion',
        debugShowCheckedModeBanner: false,
        locale: charmpionLocale,
        supportedLocales: charmpionLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        initialBinding: BindingsBuilder(() {
          Get.put<ApiService>(ApiService(), permanent: true);
          Get.put<CartService>(CartService(), permanent: true);
          Get.put<WishlistService>(WishlistService(), permanent: true);
          Get.put<NotificationService>(NotificationService(), permanent: true);
        }),
        theme: charmpionTheme(),
        initialRoute: '/',
        getPages: AppPages.pages,
      );
}
