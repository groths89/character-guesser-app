import 'package:shared_preferences/shared_preferences.dart';

import '../features/number_paint/logic/paint_puzzle.dart';

/// Saves which cells have been painted, so a picture can be finished later,
/// and remembers which pictures are done.
class PaintProgressService {
  static const _completedKey = 'paint_completed';

  static String _id(String image, PaintDifficulty d) => '$image|${d.name}';

  /// Painted cells as a string of '0'/'1', one per cell. Null if not started.
  static Future<List<bool>?> loadPainted(
    String image,
    PaintDifficulty d,
    int cellCount,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('paint_cells:${_id(image, d)}');
    if (saved == null || saved.length != cellCount) return null;
    return [for (int i = 0; i < saved.length; i++) saved.codeUnitAt(i) == 0x31];
  }

  static Future<void> savePainted(
    String image,
    PaintDifficulty d,
    List<bool> painted,
    double fraction,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final id = _id(image, d);
    await prefs.setString(
      'paint_cells:$id',
      painted.map((p) => p ? '1' : '0').join(),
    );
    await prefs.setInt('paint_percent:$id', (fraction * 100).floor());
  }

  static Future<void> clear(String image, PaintDifficulty d) async {
    final prefs = await SharedPreferences.getInstance();
    final id = _id(image, d);
    await prefs.remove('paint_cells:$id');
    await prefs.remove('paint_percent:$id');
  }

  static Future<void> markCompleted(String image, PaintDifficulty d) async {
    final prefs = await SharedPreferences.getInstance();
    final done = prefs.getStringList(_completedKey) ?? [];
    final id = _id(image, d);
    if (!done.contains(id)) {
      done.add(id);
      await prefs.setStringList(_completedKey, done);
    }
  }

  /// Percent painted for every picture started at this difficulty, keyed by
  /// image path. Finished pictures report 100.
  static Future<Map<String, int>> progressFor(PaintDifficulty d) async {
    final prefs = await SharedPreferences.getInstance();
    final result = <String, int>{};
    final suffix = '|${d.name}';
    for (final key in prefs.getKeys()) {
      if (key.startsWith('paint_percent:') && key.endsWith(suffix)) {
        final image = key.substring(
          'paint_percent:'.length,
          key.length - suffix.length,
        );
        result[image] = prefs.getInt(key) ?? 0;
      }
    }
    for (final id in prefs.getStringList(_completedKey) ?? const <String>[]) {
      if (id.endsWith(suffix)) {
        result[id.substring(0, id.length - suffix.length)] = 100;
      }
    }
    return result;
  }
}
