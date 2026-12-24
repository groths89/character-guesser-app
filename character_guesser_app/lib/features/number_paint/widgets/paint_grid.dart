import 'package:flutter/material.dart';

import '../logic/paint_puzzle.dart';

/// The paintable picture. Tap or drag across cells to paint them.
class PaintGrid extends StatelessWidget {
  const PaintGrid({
    super.key,
    required this.puzzle,
    required this.painted,
    required this.selectedColor,
    required this.onCellTouched,
    this.showNumbers = true,
  });

  final PaintPuzzle puzzle;
  final List<bool> painted;
  final int selectedColor;

  /// Called with the cell index under the finger; [isDrag] is false for the
  /// first touch of a stroke.
  final void Function(int cell, {required bool isDrag}) onCellTouched;

  /// False once the picture is finished, to show it clean.
  final bool showNumbers;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: puzzle.cols / puzzle.rows,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          int? cellAt(Offset p) {
            final col = (p.dx / size.width * puzzle.cols).floor();
            final row = (p.dy / size.height * puzzle.rows).floor();
            if (col < 0 ||
                row < 0 ||
                col >= puzzle.cols ||
                row >= puzzle.rows) {
              return null;
            }
            return row * puzzle.cols + col;
          }

          void touch(Offset p, bool isDrag) {
            final cell = cellAt(p);
            if (cell != null) onCellTouched(cell, isDrag: isDrag);
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => touch(d.localPosition, false),
            onPanStart: (d) => touch(d.localPosition, true),
            onPanUpdate: (d) => touch(d.localPosition, true),
            child: RepaintBoundary(
              child: CustomPaint(
                size: size,
                painter: _GridPainter(
                  puzzle: puzzle,
                  painted: List.of(painted),
                  selectedColor: selectedColor,
                  showNumbers: showNumbers,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.puzzle,
    required this.painted,
    required this.selectedColor,
    required this.showNumbers,
  });

  final PaintPuzzle puzzle;
  final List<bool> painted;
  final int selectedColor;
  final bool showNumbers;

  static const _highlight = Color(0xFFBAE6FD);
  static const _gridLine = Color(0xFFCBD5E1);

  @override
  void paint(Canvas canvas, Size size) {
    final cw = size.width / puzzle.cols;
    final ch = size.height / puzzle.rows;
    final fill = Paint();
    final line = Paint()
      ..color = _gridLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;

    // Lay out each number once, in a normal and a highlighted style.
    final fontSize = (ch < cw ? ch : cw) * 0.55;
    TextPainter label(int n, Color color) => TextPainter(
      text: TextSpan(
        text: '$n',
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          color: color,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final plain = [
      for (int i = 0; i < puzzle.palette.length; i++)
        label(i + 1, const Color(0xFF94A3B8)),
    ];
    final strong = [
      for (int i = 0; i < puzzle.palette.length; i++)
        label(i + 1, const Color(0xFF0C4A6E)),
    ];

    for (int r = 0; r < puzzle.rows; r++) {
      for (int c = 0; c < puzzle.cols; c++) {
        final i = r * puzzle.cols + c;
        final color = puzzle.cells[i];
        if (color < 0) continue;
        final rect = Rect.fromLTWH(c * cw, r * ch, cw, ch);
        if (painted[i]) {
          fill.color = Color(puzzle.palette[color]);
          // Slight overlap hides hairline seams between painted cells.
          canvas.drawRect(rect.inflate(0.3), fill);
          continue;
        }
        final selected = color == selectedColor;
        fill.color = selected ? _highlight : Colors.white;
        canvas.drawRect(rect, fill);
        canvas.drawRect(rect, line);
        if (showNumbers && fontSize >= 5) {
          final tp = selected ? strong[color] : plain[color];
          tp.paint(canvas, rect.center - Offset(tp.width / 2, tp.height / 2));
        }
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.selectedColor != selectedColor ||
      old.showNumbers != showNumbers ||
      old.puzzle != puzzle ||
      !_listEquals(old.painted, painted);

  static bool _listEquals(List<bool> a, List<bool> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
