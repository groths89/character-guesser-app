import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// How big the grid is and how many colors the picture uses.
enum PaintDifficulty {
  easy('Easy', '🐣', gridSize: 16, maxColors: 6),
  medium('Medium', '🦊', gridSize: 22, maxColors: 9),
  hard('Hard', '🦁', gridSize: 28, maxColors: 12);

  const PaintDifficulty(
    this.label,
    this.emoji, {
    required this.gridSize,
    required this.maxColors,
  });

  final String label;
  final String emoji;

  /// Number of cells along the picture's longest side.
  final int gridSize;
  final int maxColors;
}

/// A paint-by-numbers picture: a grid of cells, each holding a palette index
/// (its number minus one), or -1 for see-through cells that are not painted.
class PaintPuzzle {
  PaintPuzzle({
    required this.cols,
    required this.rows,
    required this.cells,
    required this.palette,
  }) : colorCounts = List<int>.filled(palette.length, 0) {
    for (final c in cells) {
      if (c >= 0) colorCounts[c]++;
    }
  }

  final int cols;
  final int rows;
  final List<int> cells;

  /// ARGB values, ordered so color 1 is the one used by the most cells.
  final List<int> palette;
  final List<int> colorCounts;

  int get paintableCount => colorCounts.fold(0, (a, b) => a + b);

  static final Map<String, PaintPuzzle> _cache = {};

  /// Builds the puzzle for a character image. The result is the same every
  /// time for the same image and difficulty, so saved progress stays valid.
  static Future<PaintPuzzle> load(
    String imagePath,
    PaintDifficulty difficulty,
  ) async {
    final key = '$imagePath|${difficulty.name}';
    final cached = _cache[key];
    if (cached != null) return cached;

    final data = await rootBundle.load(imagePath);
    final buffer = await ui.ImmutableBuffer.fromUint8List(
      data.buffer.asUint8List(),
    );
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    // Decode small: plenty of detail for a 28-cell grid, and far less memory.
    const maxSide = 256;
    final scale = maxSide / max(descriptor.width, descriptor.height);
    final width = max(1, (descriptor.width * min(1.0, scale)).round());
    final height = max(1, (descriptor.height * min(1.0, scale)).round());
    final codec = await descriptor.instantiateCodec(
      targetWidth: width,
      targetHeight: height,
    );
    final frame = await codec.getNextFrame();
    final bytes = await frame.image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    frame.image.dispose();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();

    final puzzle = await compute(
      buildFromPixels,
      PuzzleInput(
        rgba: bytes!.buffer.asUint8List(),
        width: width,
        height: height,
        gridSize: difficulty.gridSize,
        maxColors: difficulty.maxColors,
      ),
    );
    _cache[key] = puzzle;
    return puzzle;
  }

  /// Turns raw RGBA pixels into a puzzle. Pure Dart, so it runs in an isolate
  /// and in unit tests.
  static PaintPuzzle buildFromPixels(PuzzleInput input) {
    final w = input.width, h = input.height, px = input.rgba;
    bool opaque(int x, int y) => px[(y * w + x) * 4 + 3] >= 128;

    // 1. Crop away the see-through border around the character.
    int minX = w, minY = h, maxX = -1, maxY = -1;
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        if (opaque(x, y)) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < 0) {
      return PaintPuzzle(cols: 1, rows: 1, cells: [-1], palette: const []);
    }
    final bw = maxX - minX + 1, bh = maxY - minY + 1;

    // 2. Pick the grid shape from the cropped picture's shape. Aim for a
    //    similar number of cells whatever the shape, but keep wide pictures
    //    no more than [gridSize] across so cells stay finger-sized.
    final n = input.gridSize;
    final aspect = bw / bh;
    var cols = sqrt(n * n * 0.8 * aspect).round();
    var rows = sqrt(n * n * 0.8 / aspect).round();
    if (cols > n) {
      cols = n;
      rows = (n / aspect).round();
    }
    final maxRows = (n * 1.5).round();
    if (rows > maxRows) {
      rows = maxRows;
      cols = (rows * aspect).round();
    }
    cols = max(4, cols);
    rows = max(4, rows);

    // 3. Find the main colors with k-means over a sample of opaque pixels.
    final samples = <List<double>>[];
    final opaqueCount = _countOpaque(px, w, minX, minY, maxX, maxY);
    final stride = max(1, opaqueCount ~/ 6000);
    int seen = 0;
    for (int y = minY; y <= maxY; y++) {
      for (int x = minX; x <= maxX; x++) {
        if (!opaque(x, y)) continue;
        if (seen++ % stride != 0) continue;
        final i = (y * w + x) * 4;
        samples.add([
          px[i].toDouble(),
          px[i + 1].toDouble(),
          px[i + 2].toDouble(),
        ]);
      }
    }
    var centers = _kMeans(samples, input.maxColors);
    centers = _mergeSimilar(centers, samples);

    // 4. Each cell takes the color most of its pixels belong to.
    final total = List<int>.filled(cols * rows, 0);
    final votes = List<List<int>>.generate(
      cols * rows,
      (_) => List<int>.filled(centers.length, 0),
    );
    final opaqueInCell = List<int>.filled(cols * rows, 0);
    for (int y = minY; y <= maxY; y++) {
      final row = min(rows - 1, (y - minY) * rows ~/ bh);
      for (int x = minX; x <= maxX; x++) {
        final col = min(cols - 1, (x - minX) * cols ~/ bw);
        final cell = row * cols + col;
        total[cell]++;
        if (!opaque(x, y)) continue;
        opaqueInCell[cell]++;
        final i = (y * w + x) * 4;
        votes[cell][_nearest(
          centers,
          px[i].toDouble(),
          px[i + 1].toDouble(),
          px[i + 2].toDouble(),
        )]++;
      }
    }
    final cells = List<int>.generate(cols * rows, (cell) {
      if (total[cell] == 0 || opaqueInCell[cell] * 2 < total[cell]) return -1;
      final v = votes[cell];
      int best = 0;
      for (int k = 1; k < v.length; k++) {
        if (v[k] > v[best]) best = k;
      }
      return best;
    });

    // 5. Fold colors used by only a cell or two into their closest neighbor,
    //    then number colors from most used to least used.
    final counts = List<int>.filled(centers.length, 0);
    for (final c in cells) {
      if (c >= 0) counts[c]++;
    }
    final keep = [
      for (int k = 0; k < centers.length; k++)
        if (counts[k] >= 3) k,
    ];
    if (keep.isEmpty) {
      keep.addAll([
        for (int k = 0; k < centers.length; k++)
          if (counts[k] > 0) k,
      ]);
    }
    keep.sort((a, b) => counts[b].compareTo(counts[a]));
    final keptCenters = [for (final k in keep) centers[k]];
    final remap = List<int>.generate(centers.length, (k) {
      final idx = keep.indexOf(k);
      return idx >= 0
          ? idx
          : _nearest(keptCenters, centers[k][0], centers[k][1], centers[k][2]);
    });
    for (int i = 0; i < cells.length; i++) {
      if (cells[i] >= 0) cells[i] = remap[cells[i]];
    }

    return PaintPuzzle(
      cols: cols,
      rows: rows,
      cells: cells,
      palette: [
        for (final c in keptCenters)
          0xFF000000 |
              (c[0].round() << 16) |
              (c[1].round() << 8) |
              c[2].round(),
      ],
    );
  }

  static int _countOpaque(
    Uint8List px,
    int w,
    int minX,
    int minY,
    int maxX,
    int maxY,
  ) {
    int count = 0;
    for (int y = minY; y <= maxY; y++) {
      for (int x = minX; x <= maxX; x++) {
        if (px[(y * w + x) * 4 + 3] >= 128) count++;
      }
    }
    return count;
  }

  static double _dist2(List<double> c, double r, double g, double b) {
    final dr = c[0] - r, dg = c[1] - g, db = c[2] - b;
    return dr * dr + dg * dg + db * db;
  }

  static int _nearest(
    List<List<double>> centers,
    double r,
    double g,
    double b,
  ) {
    int best = 0;
    double bestD = double.infinity;
    for (int k = 0; k < centers.length; k++) {
      final d = _dist2(centers[k], r, g, b);
      if (d < bestD) {
        bestD = d;
        best = k;
      }
    }
    return best;
  }

  /// k-means with k-means++ starting points. Seeded so it is repeatable.
  static List<List<double>> _kMeans(List<List<double>> pts, int k) {
    final rnd = Random(42);
    final centers = <List<double>>[List.of(pts[rnd.nextInt(pts.length)])];
    final d2 = List<double>.filled(pts.length, double.infinity);
    while (centers.length < k) {
      double sum = 0;
      for (int i = 0; i < pts.length; i++) {
        final d = _dist2(centers.last, pts[i][0], pts[i][1], pts[i][2]);
        if (d < d2[i]) d2[i] = d;
        sum += d2[i];
      }
      if (sum == 0) break; // Fewer distinct colors than k.
      double target = rnd.nextDouble() * sum;
      int pick = 0;
      for (; pick < pts.length - 1; pick++) {
        target -= d2[pick];
        if (target <= 0) break;
      }
      centers.add(List.of(pts[pick]));
    }

    final assign = List<int>.filled(pts.length, 0);
    for (int iter = 0; iter < 15; iter++) {
      final sums = List.generate(centers.length, (_) => [0.0, 0.0, 0.0, 0.0]);
      for (int i = 0; i < pts.length; i++) {
        final p = pts[i];
        final a = _nearest(centers, p[0], p[1], p[2]);
        assign[i] = a;
        sums[a][0] += p[0];
        sums[a][1] += p[1];
        sums[a][2] += p[2];
        sums[a][3]++;
      }
      for (int c = 0; c < centers.length; c++) {
        if (sums[c][3] > 0) {
          centers[c] = [
            sums[c][0] / sums[c][3],
            sums[c][1] / sums[c][3],
            sums[c][2] / sums[c][3],
          ];
        }
      }
    }
    return centers;
  }

  /// Joins colors that look almost the same, so kids are not asked to tell
  /// two nearly identical shades apart.
  static List<List<double>> _mergeSimilar(
    List<List<double>> centers,
    List<List<double>> pts,
  ) {
    const threshold = 32.0 * 32.0;
    final weights = List<int>.filled(centers.length, 0);
    for (final p in pts) {
      weights[_nearest(centers, p[0], p[1], p[2])]++;
    }
    final cs = [
      for (int i = 0; i < centers.length; i++) (c: centers[i], w: weights[i]),
    ];
    bool merged = true;
    while (merged && cs.length > 1) {
      merged = false;
      for (int i = 0; i < cs.length && !merged; i++) {
        for (int j = i + 1; j < cs.length && !merged; j++) {
          if (_dist2(cs[i].c, cs[j].c[0], cs[j].c[1], cs[j].c[2]) < threshold) {
            final wi = max(1, cs[i].w), wj = max(1, cs[j].w), wt = wi + wj;
            cs[i] = (
              c: [
                for (int ch = 0; ch < 3; ch++)
                  (cs[i].c[ch] * wi + cs[j].c[ch] * wj) / wt,
              ],
              w: cs[i].w + cs[j].w,
            );
            cs.removeAt(j);
            merged = true;
          }
        }
      }
    }
    return [for (final c in cs) c.c];
  }
}

class PuzzleInput {
  const PuzzleInput({
    required this.rgba,
    required this.width,
    required this.height,
    required this.gridSize,
    required this.maxColors,
  });

  final Uint8List rgba;
  final int width;
  final int height;
  final int gridSize;
  final int maxColors;
}
