import 'package:flutter/material.dart';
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
        initialBinding: BindingsBuilder(() {
          Get.put<ApiService>(ApiService(), permanent: true);
          Get.put<CartService>(CartService(), permanent: true);
          Get.put<WishlistService>(WishlistService(), permanent: true);
          Get.put<NotificationService>(NotificationService(), permanent: true);
        }),
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: CharmpionPalette.clean,
          colorScheme: ColorScheme.fromSeed(
            seedColor: CharmpionPalette.sea,
            surface: CharmpionPalette.clean,
          ).copyWith(
            primary: CharmpionPalette.deepSea,
            secondary: CharmpionPalette.blush,
            tertiary: CharmpionPalette.cherry,
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: CharmpionPalette.clean,
            foregroundColor: CharmpionPalette.ink,
            surfaceTintColor: Colors.transparent,
          ),
          navigationBarTheme: NavigationBarThemeData(
            backgroundColor: CharmpionPalette.clean,
            indicatorColor: CharmpionPalette.heaven.withValues(alpha: .42),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 46),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          fontFamily: 'Roboto',
        ),
        initialRoute: '/',
        getPages: AppPages.pages,
      );
}
