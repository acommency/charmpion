import 'package:flutter/material.dart';

/// The Charmpion palette: SEA, HEAVEN, CLEAN, BLUSH and LIPS, plus darker
/// shades of them for text and buttons that need stronger contrast.
abstract final class CharmpionPalette {
  static const sea = Color(0xFF4295CB);
  static const heaven = Color(0xFF97BBDF);
  static const clean = Color(0xFFFEF6F3);
  static const blush = Color(0xFFFFA9B5);
  static const lips = Color(0xFFDF5E67);

  /// Darker SEA for buttons and headings; white text on it passes contrast.
  static const deepSea = Color(0xFF205B81);

  /// Darker LIPS for prices and small red text on light backgrounds.
  static const cherry = Color(0xFFAA394D);
  static const ink = Color(0xFF263A4A);
  static const mutedInk = Color(0xFF526C80);
  static const gold = Color(0xFFF5A623);
  static const line = Color(0xFFD4E3F0);
  static const haze = Color(0xFFE4EFF8);

  static const morning = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [heaven, clean, blush],
    stops: [0, .57, 1],
  );
  static const coastal = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [deepSea, Color(0xFF27749F)],
  );
  static const rose = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [clean, blush],
  );
  static const mist = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Colors.white, haze],
  );
}

/// Vietnamese for Material's own text: date pickers, copy/paste menus,
/// tooltips and screen-reader labels. Shared by the shop and the admin app.
const charmpionLocale = Locale('vi', 'VN');
const charmpionLocales = [charmpionLocale, Locale('en')];

/// The look shared by the shop app and the admin web app.
ThemeData charmpionTheme() => ThemeData(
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
          borderSide: const BorderSide(color: CharmpionPalette.sea, width: 1.6),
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
    );
