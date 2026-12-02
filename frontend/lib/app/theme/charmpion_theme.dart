import 'package:flutter/material.dart';

abstract final class CharmpionPalette {
  static const sea = Color(0xFF4295CB);
  static const heaven = Color(0xFF97BBDF);
  static const clean = Color(0xFFFEF6F3);
  static const blush = Color(0xFFFFA9B5);
  static const lips = Color(0xFFDF5E67);
  static const ink = Color(0xFF263A4A);
  static const mutedInk = Color(0xFF526C80);
  static const deepSea = Color(0xFF205B81);
  static const cherry = Color(0xFFAA394D);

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
    colors: [Colors.white, Color(0xFFE4EFF8)],
  );
}
