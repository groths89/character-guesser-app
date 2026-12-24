import 'package:character_guesser_app/features/number_paint/logic/paint_puzzle.dart';
import 'package:character_guesser_app/features/number_paint/screens/paint_by_numbers_screen.dart';
import 'package:character_guesser_app/features/number_paint/screens/paint_canvas_screen.dart';
import 'package:character_guesser_app/features/number_paint/widgets/paint_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _mario = {
  'name': 'Mario',
  'image': 'assets/characters/super_mario/mario.png',
  'category': 'Super Mario',
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('paint screen loads, paints a cell, and fits a phone', (t) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);

    await t.pumpWidget(
      const MaterialApp(
        home: PaintCanvasScreen(
          character: _mario,
          difficulty: PaintDifficulty.easy,
        ),
      ),
    );
    await t.runAsync(
      () => PaintPuzzle.load(_mario['image']!, PaintDifficulty.easy),
    );
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
    await t.pump();

    expect(find.byType(PaintGrid), findsOneWidget);
    final puzzle = await t.runAsync(
      () => PaintPuzzle.load(_mario['image']!, PaintDifficulty.easy),
    );
    expect(find.text('0%'), findsOneWidget);

    // Paint every cell, one color at a time, until the picture is done.
    final grid = t.getRect(find.byType(PaintGrid));
    final cw = grid.width / puzzle!.cols, ch = grid.height / puzzle.rows;
    for (int color = 0; color < puzzle.palette.length; color++) {
      await t.tap(find.text('${color + 1}').last);
      await t.pump();
      for (int i = 0; i < puzzle.cells.length; i++) {
        if (puzzle.cells[i] != color) continue;
        final col = i % puzzle.cols, row = i ~/ puzzle.cols;
        await t.tapAt(
          grid.topLeft + Offset((col + 0.5) * cw, (row + 0.5) * ch),
        );
        await t.pump();
      }
    }
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('🎨 Masterpiece! 🎉'), findsOneWidget);
    expect(find.text('PAINT AGAIN'), findsOneWidget);
    await t.pump(const Duration(seconds: 2)); // let the tip fade
    expect(t.takeException(), isNull);
  });

  testWidgets('picker lists characters at a phone size', (t) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);

    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: PaintByNumbersScreen(allCharacters: [_mario])),
      ),
    );
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    expect(find.text('Mario'), findsOneWidget);
    expect(find.text('🐣 Easy'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
