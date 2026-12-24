import 'dart:io';

import 'package:character_guesser_app/models/data.dart';
import 'package:character_guesser_app/services/asset_check.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Checks that the sound files in assets/sounds/ are bundled into the app and
/// that the game will see them (the sound button lights up for these
/// characters). Run with: flutter test test/sound_assets_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final characters = CharacterData.getAllCharacters();
  final withSoundFile = characters
      .where((c) => File(c['sound'] ?? '').existsSync())
      .toList();

  setUpAll(AssetCheck.init);

  test('there are sound files to check', () {
    expect(withSoundFile, isNotEmpty);
  });

  test('every sound file on disk is bundled and seen by the game', () {
    final notSeen = [
      for (final c in withSoundFile)
        if (!AssetCheck.hasSound(c)) '${c['category']}: ${c['name']}',
    ];
    expect(notSeen, isEmpty, reason: 'Not bundled: check pubspec.yaml assets');
  });

  test('every bundled sound loads and is not empty', () async {
    for (final c in withSoundFile) {
      final data = await rootBundle.load(c['sound']!);
      expect(data.lengthInBytes, greaterThan(1000), reason: c['sound']);
    }
  });

  test('characters without a sound file are not marked as having one', () {
    final wrong = characters
        .where((c) => !File(c['sound'] ?? '').existsSync())
        .where(AssetCheck.hasSound)
        .map((c) => c['name'])
        .toList();
    expect(wrong, isEmpty);
  });

  test('every file in assets/sounds belongs to a character', () {
    final used = characters.map((c) => c['sound']).toSet();
    final stray = Directory('assets/sounds')
        .listSync()
        .whereType<File>()
        .map((f) => f.path)
        .where((p) => p.endsWith('.mp3') && !used.contains(p))
        .toList();
    expect(stray, isEmpty, reason: 'Misnamed sound files');
  });
}
