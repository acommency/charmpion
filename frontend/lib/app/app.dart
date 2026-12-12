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
            error: CharmpionPalette.cherry,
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
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: CharmpionPalette.deepSea,
              side: const BorderSide(color: CharmpionPalette.heaven),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: CharmpionPalette.line),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  const BorderSide(color: CharmpionPalette.sea, width: 1.6),
            ),
          ),
          chipTheme: const ChipThemeData(
            backgroundColor: Colors.white,
            selectedColor: CharmpionPalette.haze,
            side: BorderSide(color: CharmpionPalette.line),
          ),
          cardTheme: CardThemeData(
            color: Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: CharmpionPalette.haze),
            ),
          ),
          snackBarTheme: const SnackBarThemeData(
            behavior: SnackBarBehavior.floating,
            backgroundColor: CharmpionPalette.ink,
          ),
          badgeTheme: const BadgeThemeData(
            backgroundColor: CharmpionPalette.lips,
          ),
          progressIndicatorTheme: const ProgressIndicatorThemeData(
            color: CharmpionPalette.sea,
          ),
          fontFamily: 'Roboto',
        ),
        initialRoute: '/',
        getPages: AppPages.pages,
      );
}
