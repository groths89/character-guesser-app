import 'package:audioplayers/audioplayers.dart';
import 'package:character_guesser_app/models/data.dart';
import 'package:character_guesser_app/services/asset_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Plays every bundled character sound on a real device or simulator, the
/// same way the game's sound button does, and checks it actually plays.
/// Run with: flutter test integration_test/sound_playback_test.dart -d "iPhone 16"
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('every character sound plays', (tester) async {
    await AssetCheck.init();
    final withSound = CharacterData.getAllCharacters()
        .where(AssetCheck.hasSound)
        .toList();
    expect(withSound, isNotEmpty);

    final player = AudioPlayer();
    await player.setVolume(0); // silent: we only check that playback runs
    final failed = <String>[];

    for (final c in withSound) {
      // Same path handling as GamePage._playSoundHint.
      final path = c['sound']!.substring('assets/'.length);
      try {
        await player.play(AssetSource(path));
        // Wait until the clip has really started moving.
        var played = Duration.zero;
        for (
          var i = 0;
          i < 40 && played < const Duration(milliseconds: 300);
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          played = await player.getCurrentPosition() ?? Duration.zero;
        }
        final length = await player.getDuration();
        if (played < const Duration(milliseconds: 300)) {
          failed.add('${c['sound']} (never started)');
        } else {
          // ignore: avoid_print
          print('OK  ${c['sound']}  ${length?.inMilliseconds ?? '?'} ms');
        }
      } catch (e) {
        failed.add('${c['sound']} ($e)');
      }
      await player.stop();
    }
    await player.dispose();

    // ignore: avoid_print
    print(
      'Played ${withSound.length - failed.length}/${withSound.length} sounds',
    );
    expect(failed, isEmpty);
  });
}
