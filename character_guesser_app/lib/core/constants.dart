import 'package:flutter/material.dart';

class AppColors {
  static const Color carnivalSky = Color(0xFF38BDF8);
  static const Color carnivalSkyDeep = Color(0xFF0284C7);
  static const Color carnivalGold = Color(0xFFFDC003);
  static const Color carnivalAmber = Color(0xFFF59E0B);
  static const Color carnivalSun = Color(0xFFFDE047);
  static const Color carnivalLime = Color(0xFF22C55E);
  static const Color carnivalPink = Color(0xFFFF3385);
  static const Color carnivalCyan = Color(0xFF00E5FF);
  static const Color onSurface = Color(0xFF111C2D);
  static const Color surfaceContainer = Color(0xE7EEFF);
}

class GameSettings {
  /// When true, a character only shows up in the guessing game if its sound
  /// clip exists in assets/sounds/. Leave this false until you've added
  /// sounds, otherwise every category will be empty.
  /// Run `dart run tool/check_assets.dart` to see what's missing.
  static const bool requireSoundClip = false;
}
