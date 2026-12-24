// Reports which characters are missing their image or sound file.
//
// Run from the character_guesser_app folder:
//   dart run tool/check_assets.dart                      summary of every category
//   dart run tool/check_assets.dart --category madagascar
//                                                        just one category
//   dart run tool/check_assets.dart --missing-sounds --category "toy story"
//                                                        sound names still needed
//
// Category names ignore case, spaces and underscores ("Toy Story", toy_story,
// toystory all work). Use --category all to list missing sounds for everything.
import 'dart:io';

import 'package:character_guesser_app/models/data.dart';

void main(List<String> args) {
  final listSounds = args.contains('--missing-sounds');
  final categoryArg = _categoryArg(args);

  final byCategory = <String, List<Map<String, String>>>{};
  for (final c in CharacterData.getAllCharacters()) {
    byCategory.putIfAbsent(c['category']!, () => []).add(c);
  }

  var selected = byCategory.keys.toList();
  if (categoryArg != null && _normalize(categoryArg) != 'all') {
    selected = selected
        .where((k) => _normalize(k).contains(_normalize(categoryArg)))
        .toList();
    if (selected.isEmpty) {
      stderr.writeln('No category matches "$categoryArg". Categories:');
      for (final k in byCategory.keys) {
        stderr.writeln('  ${_normalize(k)}');
      }
      exit(1);
    }
  } else if (listSounds && categoryArg == null) {
    // Without a category the full list is ~250 lines, so show the summary
    // and say how to narrow it down.
    _printSummary(byCategory, byCategory.keys);
    stdout.writeln(
      '\nAdd --category <name> to list the missing sounds for one category '
      '(or --category all for everything).',
    );
    return;
  }

  _printSummary(byCategory, selected);

  if (listSounds) {
    for (final category in selected) {
      final missing = byCategory[category]!
          .where((c) => !_exists(c['sound']))
          .toList();
      if (missing.isEmpty) continue;
      stdout.writeln('\n$category: ${missing.length} sounds needed');
      for (final c in missing) {
        final sound = c['sound'];
        final soundName = sound == null || sound.isEmpty
            ? '(no sound path in data.dart)'
            : sound.split('/').last.replaceAll('.mp3', '');
        stdout.writeln('  ${soundName.padRight(36)} ${c['name']}');
      }
    }
    stdout.writeln(
      '\nAdd one with: tool/add_sound.sh <downloaded file> <name from above>',
    );
  }
}

void _printSummary(
  Map<String, List<Map<String, String>>> byCategory,
  Iterable<String> categories,
) {
  var totalReady = 0, total = 0;
  for (final category in categories) {
    final characters = byCategory[category]!;
    final noImage = characters
        .where((c) => !_exists(c['image']))
        .map((c) => c['name']);
    final soundCount = characters.where((c) => _exists(c['sound'])).length;
    final ready = characters
        .where((c) => _exists(c['image']) && _exists(c['sound']))
        .length;
    total += characters.length;
    totalReady += ready;
    stdout.writeln(
      '${category.padRight(14)} sounds $soundCount/${characters.length}'
      '${noImage.isEmpty ? '' : '   missing image: ${noImage.join(', ')}'}',
    );
  }
  if (categories.length > 1) {
    stdout.writeln('Total: $totalReady/$total characters have image + sound.');
  }
}

/// Reads `--category name` or `--category=name`.
String? _categoryArg(List<String> args) {
  for (var i = 0; i < args.length; i++) {
    if (args[i].startsWith('--category=')) {
      return args[i].substring('--category='.length);
    }
    if (args[i] == '--category' && i + 1 < args.length) return args[i + 1];
  }
  return null;
}

String _normalize(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');

bool _exists(String? path) =>
    path != null && path.isNotEmpty && File(path).existsSync();
