// Downloads character sound clips from YouTube and adds them to the app.
//
// Needs yt-dlp (brew install yt-dlp) and ffmpeg. Full downloads are kept in
// ~/Downloads/character-sounds/, then tool/add_sound.sh trims each one into
// assets/sounds/.
//
// Run from the character_guesser_app folder.
//
// ONE VIDEO -> ONE CHARACTER
//   dart run tool/fetch_sounds.dart --url <youtube link> --name madagascar_alex
//   dart run tool/fetch_sounds.dart --url <link> --name madagascar_alex --start 12 --length 4
//
// A WHOLE PLAYLIST -> A CATEGORY (videos are matched to characters by title)
//   dart run tool/fetch_sounds.dart --category madagascar --playlist <playlist link>
//   (--playlist can be given more than once; add --dry-run to only see matches,
//    --yes to skip the confirmation, --redo to replace sounds you already have)
//
// SEARCH YOUTUBE FOR EACH CHARACTER WITHOUT A SOUND (pick, listen, adjust)
//   dart run tool/fetch_sounds.dart --search --category "toy story"
//   dart run tool/fetch_sounds.dart --search --category "toy story" --name toy_story_mr_potato
//
// LISTEN AND FIX THE START OF CLIPS (uses downloads you already have)
//   dart run tool/fetch_sounds.dart --review --category madagascar
//   dart run tool/fetch_sounds.dart --review --name madagascar_private
//   Add --review to the commands above to check each clip right after download.
import 'dart:convert';
import 'dart:math';
import 'dart:io';

import 'package:character_guesser_app/models/data.dart';

final _downloadDir =
    '${Platform.environment['HOME']}/Downloads/character-sounds';

Future<void> main(List<String> rawArgs) async {
  final args = _Args(rawArgs);
  if (args.has('--help') || rawArgs.isEmpty) {
    stdout.writeln(_usage);
    return;
  }
  if (!await _hasCommand('yt-dlp')) {
    _fail('yt-dlp is not installed. Run: brew install yt-dlp');
  }
  Directory(_downloadDir).createSync(recursive: true);

  final review = args.has('--review');
  if (args.has('--search')) {
    await _searchMode(
      category:
          args.value('--category') ??
          _fail('--search needs --category <name>.'),
      only: args.value('--name'),
      extra: args.value('--words') ?? 'voice clips',
      results: int.tryParse(args.value('--results') ?? '') ?? 6,
      redo: args.has('--redo'),
      start: args.value('--start') ?? '0',
      length: args.value('--length') ?? '5',
    );
    return;
  }
  final url = args.value('--url');
  if (review && url == null && args.values('--playlist').isEmpty) {
    await _reviewExisting(
      args.value('--category'),
      args.value('--name'),
      args.value('--length') ?? '5',
    );
    return;
  }
  if (url != null) {
    final name =
        args.value('--name') ?? _fail('--url needs --name <sound name>');
    final ok = await _fetchAndAdd(
      url,
      name.replaceAll('.mp3', ''),
      start: args.value('--start') ?? '0',
      length: args.value('--length') ?? '5',
    );
    if (ok && review) {
      await _review(
        name.replaceAll('.mp3', ''),
        args.value('--start') ?? '0',
        args.value('--length') ?? '5',
      );
    }
    exit(ok ? 0 : 1);
  }

  final category = args.value('--category');
  final playlists = args.values('--playlist');
  if (category == null || playlists.isEmpty) {
    _fail('Use --url and --name, or --category and --playlist. See --help.');
  }
  await _playlistMode(
    category: category,
    playlists: playlists,
    dryRun: args.has('--dry-run'),
    yes: args.has('--yes'),
    redo: args.has('--redo'),
    review: review,
    start: args.value('--start') ?? '0',
    length: args.value('--length') ?? '5',
  );
}

Future<void> _playlistMode({
  required String category,
  required List<String> playlists,
  required bool dryRun,
  required bool yes,
  required bool redo,
  required bool review,
  required String start,
  required String length,
}) async {
  final all = CharacterData.getAllCharacters();
  final categories = all.map((c) => c['category']!).toSet();
  final match = categories
      .where((c) => _norm(c).contains(_norm(category)))
      .toList();
  if (match.isEmpty) {
    _fail(
      'No category matches "$category". Try: '
      '${categories.map(_norm).join(', ')}',
    );
  }
  final characters = all
      .where((c) => c['category'] == match.first)
      .where((c) => (c['sound'] ?? '').isNotEmpty)
      .where((c) => redo || !File(c['sound']!).existsSync())
      .toList();
  if (characters.isEmpty) {
    stdout.writeln('${match.first}: every character already has a sound.');
    return;
  }

  stdout.writeln('Reading playlist${playlists.length > 1 ? 's' : ''}...');
  final videos = <_Video>[];
  for (final p in playlists) {
    videos.addAll(await _listPlaylist(p));
  }

  // Pick the best video for each character: an exact name match beats a
  // video whose name merely starts with the character's name.
  final categoryAliases = [
    for (final c in all.where((c) => c['category'] == match.first))
      if ((c['sound'] ?? '').isNotEmpty) ..._aliases(c),
  ];
  final plan = <Map<String, String>, _Video>{};
  for (final c in characters) {
    _Video? best;
    var bestScore = 0;
    for (final v in videos) {
      final score = _matchScore(c, v, categoryAliases);
      if (score > bestScore) {
        best = v;
        bestScore = score;
      }
    }
    if (best != null) plan[c] = best;
  }

  stdout.writeln(
    '\n${match.first}: ${plan.length} of ${characters.length} '
    'missing characters found in the playlist.\n',
  );
  for (final e in plan.entries) {
    stdout.writeln('  ${e.key['name']!.padRight(30)} <- ${e.value.title}');
  }
  final unmatched = characters.where((c) => !plan.containsKey(c)).toList();
  if (unmatched.isNotEmpty) {
    stdout.writeln('\nNot found (use --url/--name for these):');
    stdout.writeln('  ${unmatched.map((c) => c['name']).join(', ')}');
  }
  if (plan.isEmpty || dryRun) return;

  if (!yes) {
    stdout.write('\nDownload and add these ${plan.length} sounds? [y/N] ');
    final answer = stdin.readLineSync()?.trim().toLowerCase();
    if (answer != 'y' && answer != 'yes') return;
  }

  var added = 0;
  final failed = <String>[];
  for (final e in plan.entries) {
    final name = e.key['sound']!.split('/').last.replaceAll('.mp3', '');
    stdout.writeln('\n${e.key['name']}');
    final ok = await _fetchAndAdd(
      e.value.url,
      name,
      start: start,
      length: length,
    );
    ok ? added++ : failed.add(e.key['name']!);
    if (ok && review && !await _review(name, start, length)) review = false;
  }
  stdout.writeln(
    '\nAdded $added sound${added == 1 ? '' : 's'}.'
    '${failed.isEmpty ? '' : ' Failed: ${failed.join(', ')}'}',
  );
}

/// Downloads the audio (or reuses an earlier download), then trims it into
/// the app with tool/add_sound.sh.
/// For each character without a sound: searches YouTube, lets you preview and
/// pick a result, downloads it, then plays the clip so you can fix the start.
Future<void> _searchMode({
  required String category,
  required String? only,
  required String extra,
  required int results,
  required bool redo,
  required String start,
  required String length,
}) async {
  final all = CharacterData.getAllCharacters();
  final match = all
      .map((c) => c['category']!)
      .toSet()
      .where((c) => _norm(c).contains(_norm(category)))
      .toList();
  if (match.isEmpty) _fail('No category matches "$category".');
  final characters = all.where((c) {
    if (c['category'] != match.first) return false;
    final sound = c['sound'] ?? '';
    if (sound.isEmpty) return false;
    final key = sound.split('/').last.replaceAll('.mp3', '');
    if (only != null) return key == only.replaceAll('.mp3', '');
    return redo || !File(sound).existsSync();
  }).toList();
  if (characters.isEmpty) {
    stdout.writeln(
      '${match.first}: nothing to search for '
      '(every character has a sound; add --redo to redo them).',
    );
    return;
  }
  stdout.writeln('${match.first}: ${characters.length} characters to find.');

  var added = 0;
  for (var i = 0; i < characters.length; i++) {
    final c = characters[i];
    final key = c['sound']!.split('/').last.replaceAll('.mp3', '');
    // Search with the plain name: no nicknames in quotes or brackets.
    final plainName = c['name']!
        .replaceAll(RegExp(r"\([^)]*\)|'[^']*'"), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    var query = '$plainName ${match.first} $extra';

    stdout.writeln('\n[${i + 1}/${characters.length}] ${c['name']}  ($key)');
    var hits = await _search(query, results);
    while (true) {
      if (hits.isEmpty) stdout.writeln('  No results for "$query".');
      for (var h = 0; h < hits.length; h++) {
        stdout.writeln(
          '  ${h + 1}. ${hits[h].title}  '
          '(${hits[h].durationText}, ${hits[h].channel})',
        );
      }
      stdout.write(
        '  Pick a number, p2 = listen to #2 first, '
        's = skip, q = quit, or type new search words / paste a link: ',
      );
      final input = (stdin.readLineSync() ?? '').trim();
      final lower = input.toLowerCase();
      if (lower == 'q') {
        stdout.writeln('\nAdded $added sound${added == 1 ? '' : 's'}.');
        return;
      }
      if (lower == 's' || input.isEmpty) break;
      final preview = RegExp(r'^p(\d+)$').firstMatch(lower);
      if (preview != null) {
        final n = int.parse(preview.group(1)!);
        if (n >= 1 && n <= hits.length) await _preview(hits[n - 1].url);
        continue;
      }
      final pick = int.tryParse(lower);
      String? url;
      if (pick != null && pick >= 1 && pick <= hits.length) {
        url = hits[pick - 1].url;
      } else if (lower.contains('youtu')) {
        url = input.replaceAll(r'\', '');
      }
      if (url != null) {
        if (await _fetchAndAdd(url, key, start: start, length: length)) {
          added++;
          if (!await _review(key, start, length)) {
            stdout.writeln('\nAdded $added sound${added == 1 ? '' : 's'}.');
            return;
          }
        }
        break;
      }
      // Anything else is a new search.
      query = input;
      hits = await _search(query, results);
    }
  }
  stdout.writeln('\nAdded $added sound${added == 1 ? '' : 's'}.');
}

class _SearchHit {
  final String url, title, channel;
  final int? seconds;
  _SearchHit(this.url, this.title, this.channel, this.seconds);
  String get durationText => seconds == null
      ? '?'
      : '${seconds! ~/ 60}:${(seconds! % 60).toString().padLeft(2, '0')}';
}

Future<List<_SearchHit>> _search(String query, int count) async {
  stdout.writeln('  searching YouTube for "$query"...');
  final r = await Process.run('yt-dlp', [
    '--flat-playlist',
    '--no-warnings',
    '--print',
    '%(id)s\t%(title)s\t%(duration)s\t%(channel)s',
    // Ask for extra results so very long videos can be dropped.
    'ytsearch${count * 2}:$query',
  ]);
  final hits = <_SearchHit>[];
  for (final line in const LineSplitter().convert(r.stdout as String)) {
    final f = line.split('\t');
    if (f.length < 4) continue;
    final secs = double.tryParse(f[2])?.round();
    if (secs != null && secs > 20 * 60) continue; // skip long videos
    hits.add(
      _SearchHit(
        'https://www.youtube.com/watch?v=${f[0]}',
        f[1].trim(),
        f[3] == 'NA' ? '?' : f[3],
        secs,
      ),
    );
    if (hits.length == count) break;
  }
  return hits;
}

/// Plays the first 15 seconds of a video without saving it.
Future<void> _preview(String url) async {
  final tmp = Directory.systemTemp.createTempSync('sound_preview');
  try {
    stdout.writeln('  fetching a preview...');
    await Process.run('yt-dlp', [
      '--no-playlist',
      '--quiet',
      '--no-warnings',
      '-x',
      '--audio-format',
      'mp3',
      '--download-sections',
      '*0-15',
      '-o',
      '${tmp.path}/preview.%(ext)s',
      url,
    ]);
    final file = File('${tmp.path}/preview.mp3');
    if (!file.existsSync()) {
      stdout.writeln('  preview failed.');
      return;
    }
    stdout.writeln('  playing...');
    await Process.run('afplay', [file.path]);
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

/// Plays each already-downloaded clip of a category (or one --name) so you
/// can fix where it starts.
Future<void> _reviewExisting(
  String? category,
  String? name,
  String length,
) async {
  final names = <String>[];
  if (name != null) {
    names.add(name.replaceAll('.mp3', ''));
  } else if (category != null) {
    final all = CharacterData.getAllCharacters();
    final match = all
        .map((c) => c['category']!)
        .toSet()
        .where((c) => _norm(c).contains(_norm(category)))
        .toList();
    if (match.isEmpty) _fail('No category matches "$category".');
    for (final c in all.where((c) => c['category'] == match.first)) {
      final key = (c['sound'] ?? '').split('/').last.replaceAll('.mp3', '');
      if (key.isNotEmpty && File('$_downloadDir/$key.mp3').existsSync()) {
        names.add(key);
      }
    }
  } else {
    _fail('--review needs --category <name> or --name <sound name>.');
  }
  if (names.isEmpty) {
    stdout.writeln('No downloads to review in $_downloadDir.');
    return;
  }
  stdout.writeln(
    'Reviewing ${names.length} clip${names.length == 1 ? '' : 's'}.',
  );
  for (final n in names) {
    stdout.writeln('\n$n');
    // Start fresh from 0 only if the app has no clip yet; otherwise play the
    // current clip first and let you nudge it.
    if (!File('assets/sounds/$n.mp3').existsSync()) {
      await _trim(n, '0', length);
    }
    if (!await _review(n, null, length)) return;
  }
}

/// Plays the trimmed clip and lets you move its start until it sounds right.
/// Returns false if you chose to stop reviewing.
Future<bool> _review(String name, String? start, String length) async {
  var current = start == null ? null : double.tryParse(start) ?? 0;
  while (true) {
    stdout.writeln(
      '  playing${current == null ? '' : ' (starts at ${_secs(current)}s)'}...',
    );
    await Process.run('afplay', ['assets/sounds/$name.mp3']);
    stdout.write(
      '  Enter = keep, r = replay, n = 2s later, b = 2s earlier, '
      'a number = start there (e.g. 8.5), q = stop reviewing: ',
    );
    final input = (stdin.readLineSync() ?? '').trim().toLowerCase();
    if (input.isEmpty) return true;
    if (input == 'q') return false;
    if (input == 'r') continue;
    final base = current ?? 0;
    final next = switch (input) {
      'n' => base + 2,
      'b' => max(0.0, base - 2),
      _ => double.tryParse(input),
    };
    if (next == null) {
      stdout.writeln('  Not sure what "$input" means, try again.');
      continue;
    }
    current = next;
    if (!await _trim(name, _secs(next), length)) return true;
  }
}

/// The YouTube video id from a watch, youtu.be or shorts link.
String _videoId(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return url;
  if (uri.host.contains('youtu.be') && uri.pathSegments.isNotEmpty) {
    return uri.pathSegments.first;
  }
  if (uri.queryParameters['v'] != null) return uri.queryParameters['v']!;
  final shorts = uri.pathSegments.indexOf('shorts');
  if (shorts >= 0 && shorts + 1 < uri.pathSegments.length) {
    return uri.pathSegments[shorts + 1];
  }
  return url;
}

String _secs(num s) =>
    s == s.roundToDouble() ? s.toInt().toString() : s.toStringAsFixed(1);

/// Trims the download in ~/Downloads/character-sounds into assets/sounds.
Future<bool> _trim(String name, String start, String length) async {
  final r = await Process.run('tool/add_sound.sh', [
    '$_downloadDir/$name.mp3',
    name,
    start,
    length,
  ]);
  stderr.write(_indent(r.stderr as String));
  return r.exitCode == 0;
}

Future<bool> _fetchAndAdd(
  String url,
  String name, {
  required String start,
  required String length,
}) async {
  final downloaded = '$_downloadDir/$name.mp3';
  // A small .source file next to each download remembers which video it came
  // from, so a new link for the same character downloads again instead of
  // reusing the old video.
  final sourceFile = File('$_downloadDir/$name.source');
  final videoId = _videoId(url);
  final sameVideo =
      File(downloaded).existsSync() &&
      sourceFile.existsSync() &&
      sourceFile.readAsStringSync().trim() == videoId;
  if (sameVideo) {
    stdout.writeln('  using earlier download of this video');
  } else {
    if (File(downloaded).existsSync()) File(downloaded).deleteSync();
    final r = await Process.run('yt-dlp', [
      '--no-playlist',
      '--quiet',
      '--no-warnings',
      '--no-simulate',
      '--print',
      '  downloading: %(title)s',
      '-x',
      '--audio-format',
      'mp3',
      '-o',
      '$_downloadDir/$name.%(ext)s',
      url,
    ]);
    stdout.write(r.stdout as String);
    if (r.exitCode != 0 || !File(downloaded).existsSync()) {
      stderr.writeln('  download failed: ${(r.stderr as String).trim()}');
      return false;
    }
    sourceFile.writeAsStringSync(videoId);
  }
  final r = await Process.run('tool/add_sound.sh', [
    downloaded,
    name,
    start,
    length,
  ]);
  stdout.write(_indent(r.stdout as String));
  stderr.write(_indent(r.stderr as String));
  return r.exitCode == 0;
}

class _Video {
  final String title;
  final String url;
  _Video(this.title, this.url);

  /// "Madagascar Kartz - King Julien Voice Clips (English)" -> "king julien"
  String get characterPart {
    // Split on dashes, bars or colons used as separators: "Game - Name",
    // "Comparison- Name", "Game | Name". Hyphens inside names (Bob-omb) stay.
    final parts = title
        .split(RegExp(r'\s*[-–—|:]\s+|\s+[-–—|:]\s*'))
        .where((p) => p.trim().isNotEmpty)
        .toList();
    var t = parts.isEmpty ? title : parts.last;
    t = t.replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ');
    t = t.replaceAll(
      RegExp(
        r'\b(voice ?clips?|voice ?lines?|sound ?clips?|sounds?|quotes?)\b',
        caseSensitive: false,
      ),
      ' ',
    );
    return _words(t).join(' ');
  }
}

Future<List<_Video>> _listPlaylist(String url) async {
  final r = await Process.run('yt-dlp', [
    '--flat-playlist',
    '--no-warnings',
    '--print',
    '%(title)s\t%(id)s',
    url,
  ]);
  if (r.exitCode != 0) {
    _fail('Could not read playlist $url\n${r.stderr}');
  }
  return const LineSplitter()
      .convert(r.stdout as String)
      .where((l) => l.contains('\t'))
      .map((l) {
        final parts = l.split('\t');
        return _Video(parts[0], 'https://www.youtube.com/watch?v=${parts[1]}');
      })
      .toList();
}

/// Names a video might use for this character: the full name, nicknames in
/// quotes or brackets ("Sulley", "Mike"), and the short sound-file name.
List<String> _aliases(Map<String, String> c) {
  final name = c['name']!;
  final aliases = <String>{_words(name).join(' ')};
  for (final m in RegExp(r"""\(([^)]+)\)|'([^']+)'""").allMatches(name)) {
    aliases.add(_words(m.group(1) ?? m.group(2)!).join(' '));
  }
  aliases.add(
    _words(name.replaceAll(RegExp(r"\([^)]*\)|'[^']*'"), ' ')).join(' '),
  );
  final soundKey = c['sound']!.split('/').last.replaceAll('.mp3', '');
  final categoryPrefix =
      '${c['category']!.toLowerCase().replaceAll(' ', '_')}_';
  if (soundKey.startsWith(categoryPrefix)) {
    aliases.add(soundKey.substring(categoryPrefix.length).replaceAll('_', ' '));
  }
  return aliases.where((a) => a.isNotEmpty).toList();
}

/// How well a video fits a character (whole words only, so Toad never
/// matches "Toadette"):
///   3 = the video's character name is exactly theirs ("... - Alex Voice Clips")
///   2 = it starts with their name ("Koopa Troopa and Paratroopa" for Koopa)
///   1 = their name appears somewhere in the title
///   0 = no match
/// Scores 1-2 are skipped when a longer name of another character in the
/// category also fits, so Boo doesn't take the King Boo video.
int _matchScore(
  Map<String, String> character,
  _Video video,
  List<String> categoryAliases,
) {
  final namePart = video.characterPart;
  final fullTitle = ' ${_words(video.title).join(' ')} ';
  final mine = _aliases(character);
  var score = 0;
  for (final a in mine) {
    if (namePart == a) return 3;
    final s = namePart.startsWith('$a ')
        ? 2
        : fullTitle.contains(' $a ')
        ? 1
        : 0;
    if (s == 0) continue;
    final betterFit = categoryAliases.any(
      (other) =>
          other.length > a.length &&
          !mine.contains(other) &&
          ' $other '.contains(' $a ') &&
          fullTitle.contains(' $other '),
    );
    if (!betterFit && s > score) score = s;
  }
  return score;
}

List<String> _words(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r"[.']"), '')
    .split(RegExp(r'[^a-z0-9]+'))
    .where((w) => w.isNotEmpty)
    .toList();

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');

String _indent(String s) => s.isEmpty
    ? ''
    : '${s.trimRight().split('\n').map((l) => '  $l').join('\n')}\n';

Future<bool> _hasCommand(String cmd) async =>
    (await Process.run('which', [cmd])).exitCode == 0;

Never _fail(String message) {
  stderr.writeln(message);
  exit(1);
}

class _Args {
  final List<String> raw;
  _Args(this.raw);
  bool has(String flag) => raw.contains(flag);
  String? value(String flag) {
    final v = values(flag);
    return v.isEmpty ? null : v.first;
  }

  List<String> values(String flag) => _rawValues(flag)
      .map(
        (v) => v
            .replaceAll(r'\', '')
            .replaceAll(RegExp('%5C', caseSensitive: false), ''),
      )
      .toList();

  List<String> _rawValues(String flag) => [
    for (var i = 0; i < raw.length; i++)
      if (raw[i] == flag && i + 1 < raw.length)
        raw[i + 1]
      else if (raw[i].startsWith('$flag='))
        raw[i].substring(flag.length + 1),
  ];
}

const _usage = '''
Download character sounds from YouTube into the app.

One video for one character:
  dart run tool/fetch_sounds.dart --url <youtube link> --name madagascar_alex [--start 3] [--length 5]

A playlist for a whole category (matches video titles to character names):
  dart run tool/fetch_sounds.dart --category madagascar --playlist <playlist link> [--dry-run] [--yes]

Search YouTube for each character without a sound, one by one:
  dart run tool/fetch_sounds.dart --search --category "toy story" [--name toy_story_woody]
  (--words "quotes" changes the words added to each search; default "voice clips")

Options:
  --start N     seconds into the video where the clip starts (default 0)
  --length N    clip length in seconds (default 5)
  --dry-run     show which videos match which characters, download nothing
  --yes         don't ask before downloading
  --redo        also replace sounds the app already has
  --review      play each clip after adding it so you can fix its start

Listen to clips you've already downloaded and fix where they start:
  dart run tool/fetch_sounds.dart --review --category madagascar
  dart run tool/fetch_sounds.dart --review --name madagascar_private

Find sound names with: dart run tool/check_assets.dart --missing-sounds --category <name>''';
