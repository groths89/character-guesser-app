import 'dart:typed_data';

import 'package:character_guesser_app/features/number_paint/logic/paint_puzzle.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 40x20 image: transparent border, left half red, right half blue.
PuzzleInput _twoColorImage() {
  const w = 40, h = 20;
  final px = Uint8List(w * h * 4);
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      if (x < 4 || x >= 36 || y < 2 || y >= 18) continue; // see-through
      final red = x < 20;
      px[i] = red ? 230 : 20;
      px[i + 1] = 20;
      px[i + 2] = red ? 20 : 230;
      px[i + 3] = 255;
    }
  }
  return PuzzleInput(rgba: px, width: w, height: h, gridSize: 16, maxColors: 6);
}

void main() {
  test('crops the see-through border and finds the two colors', () {
    final p = PaintPuzzle.buildFromPixels(_twoColorImage());
    // Opaque area is 32x16, so the grid keeps that 2:1 shape.
    expect(p.cols, 16);
    expect(p.rows, 8);
    expect(p.palette.length, 2);
    expect(p.cells.every((c) => c >= 0), isTrue);
    // Left half all one number, right half all the other.
    final left = p.cells[0], right = p.cells[15];
    expect(left, isNot(right));
    for (int r = 0; r < p.rows; r++) {
      for (int c = 0; c < p.cols; c++) {
        expect(p.cells[r * p.cols + c], c < 8 ? left : right);
      }
    }
    expect(p.paintableCount, 128);
  });

  test('is repeatable so saved progress stays valid', () {
    final a = PaintPuzzle.buildFromPixels(_twoColorImage());
    final b = PaintPuzzle.buildFromPixels(_twoColorImage());
    expect(a.cells, b.cells);
    expect(a.palette, b.palette);
  });

  test('a fully transparent image gives an empty puzzle', () {
    final p = PaintPuzzle.buildFromPixels(
      PuzzleInput(
        rgba: Uint8List(10 * 10 * 4),
        width: 10,
        height: 10,
        gridSize: 16,
        maxColors: 6,
      ),
    );
    expect(p.paintableCount, 0);
  });
}
