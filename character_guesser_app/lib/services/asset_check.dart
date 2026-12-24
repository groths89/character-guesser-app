import 'package:flutter/services.dart';

import '../core/constants.dart';

/// Checks which character files (image, sound) are actually bundled with the
/// app, so characters with missing files never show up in a game.
class AssetCheck {
  static Set<String>? _bundled;

  /// Loads the list of bundled assets. Safe to call more than once.
  static Future<void> init() async {
    if (_bundled != null) return;
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    _bundled = manifest.listAssets().toSet();
  }

  static bool exists(String? path) =>
      path != null && path.isNotEmpty && (_bundled?.contains(path) ?? false);

  static bool hasSound(Map<String, String> character) =>
      exists(character['sound']);

  /// A character can be guessed if its image exists and, when
  /// [GameSettings.requireSoundClip] is on, its sound clip exists too.
  static bool isPlayable(Map<String, String> character) =>
      exists(character['image']) &&
      (!GameSettings.requireSoundClip || hasSound(character));

  static List<Map<String, String>> playable(
    List<Map<String, String>> characters,
  ) => characters.where(isPlayable).toList();
}
