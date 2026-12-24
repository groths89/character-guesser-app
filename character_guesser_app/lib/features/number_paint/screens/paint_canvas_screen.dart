import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants.dart';
import '../../../services/paint_progress_service.dart';
import '../../../shared/top_header.dart';
import '../logic/paint_puzzle.dart';
import '../widgets/paint_grid.dart';

/// Paint one character: pick a numbered color, then paint every cell with
/// that number until the whole picture is filled in.
class PaintCanvasScreen extends StatefulWidget {
  const PaintCanvasScreen({
    super.key,
    required this.character,
    required this.difficulty,
  });

  final Map<String, String> character;
  final PaintDifficulty difficulty;

  @override
  State<PaintCanvasScreen> createState() => _PaintCanvasScreenState();
}

class _PaintCanvasScreenState extends State<PaintCanvasScreen> {
  PaintPuzzle? _puzzle;
  late List<bool> _painted;
  late List<int> _remaining; // Unpainted cells left, per color.
  int _selected = 0;
  bool _peeking = false;
  bool _done = false;
  String? _error;
  String? _tip;
  Timer? _tipTimer;
  Timer? _saveTimer;

  String get _image => widget.character['image']!;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final puzzle = await PaintPuzzle.load(_image, widget.difficulty);
      final saved = await PaintProgressService.loadPainted(
        _image,
        widget.difficulty,
        puzzle.cells.length,
      );
      if (!mounted) return;
      setState(() {
        _puzzle = puzzle;
        _painted = saved ?? List<bool>.filled(puzzle.cells.length, false);
        _recount();
        _done = _remaining.every((r) => r == 0);
        _selected = _firstUnfinished(0);
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _recount() {
    final p = _puzzle!;
    _remaining = List.of(p.colorCounts);
    for (int i = 0; i < p.cells.length; i++) {
      if (_painted[i] && p.cells[i] >= 0) _remaining[p.cells[i]]--;
    }
  }

  /// The next color, starting at [from], that still has cells to paint.
  int _firstUnfinished(int from) {
    for (int k = 0; k < _remaining.length; k++) {
      final c = (from + k) % _remaining.length;
      if (_remaining[c] > 0) return c;
    }
    return from.clamp(0, _remaining.isEmpty ? 0 : _remaining.length - 1);
  }

  @override
  void dispose() {
    _tipTimer?.cancel();
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      _save();
    }
    super.dispose();
  }

  void _save() {
    final p = _puzzle;
    if (p == null) return;
    final left = _remaining.fold(0, (a, b) => a + b);
    final total = p.paintableCount;
    PaintProgressService.savePainted(
      _image,
      widget.difficulty,
      _painted,
      total == 0 ? 1 : 1 - left / total,
    );
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _save);
  }

  void _onCellTouched(int cell, {required bool isDrag}) {
    final p = _puzzle;
    if (p == null || _done || _peeking) return;
    final color = p.cells[cell];
    if (color < 0 || _painted[cell]) return;

    if (color != _selected) {
      // Only a deliberate tap gets a tip; dragging past other colors is normal.
      if (!isDrag) _showTip('That spot is color ${color + 1}!');
      return;
    }

    HapticFeedback.selectionClick();
    setState(() {
      _painted[cell] = true;
      _remaining[color]--;
      if (_remaining[color] == 0) {
        if (_remaining.every((r) => r == 0)) {
          _done = true;
        } else {
          _selected = _firstUnfinished(color);
          _showTip('Color ${color + 1} is all done! ⭐');
        }
      }
    });
    _scheduleSave();
    if (_done) _finish();
  }

  void _showTip(String text) {
    _tipTimer?.cancel();
    setState(() => _tip = text);
    _tipTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _tip = null);
    });
  }

  Future<void> _finish() async {
    _saveTimer?.cancel();
    _save();
    await PaintProgressService.markCompleted(_image, widget.difficulty);
    HapticFeedback.heavyImpact();
    if (!mounted) return;
    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    _showCelebration();
  }

  void _restart() {
    PaintProgressService.clear(_image, widget.difficulty);
    setState(() {
      _painted = List<bool>.filled(_puzzle!.cells.length, false);
      _recount();
      _done = false;
      _selected = _firstUnfinished(0);
    });
  }

  void _showCelebration() {
    final name = widget.character['name'] ?? '';
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: const BorderSide(color: AppColors.carnivalGold, width: 4),
        ),
        title: const Text(
          '🎨 Masterpiece! 🎉',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.carnivalPink,
            fontWeight: FontWeight.w900,
            fontSize: 26,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 160,
              child: PaintGrid(
                puzzle: _puzzle!,
                painted: _painted,
                selectedColor: -1,
                showNumbers: false,
                onCellTouched: (_, {required isDrag}) {},
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'You painted $name!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.carnivalSkyDeep,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.carnivalLime,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              Navigator.of(context).pop();
            },
            child: const Text(
              'PAINT ANOTHER',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: TopHeader(
        showBackButton: true,
        title: '🎨 ${widget.character['name'] ?? 'Paint'}',
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF4BC0F9), Color(0xFF75D4FB), Color(0xFFC7F0FF)],
          ),
        ),
        child: SafeArea(top: false, child: _buildBody()),
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            "Oops! This picture couldn't be opened.",
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      );
    }
    final puzzle = _puzzle;
    if (puzzle == null) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    final total = puzzle.paintableCount;
    final left = _remaining.fold(0, (a, b) => a + b);
    final progress = total == 0 ? 1.0 : 1 - left / total;

    return Column(
      children: [
        const SizedBox(height: 12),
        _buildProgressRow(progress),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.carnivalGold, width: 4),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x590E7490),
                      blurRadius: 24,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: _peeking
                    ? AspectRatio(
                        aspectRatio: puzzle.cols / puzzle.rows,
                        child: Image.asset(_image, fit: BoxFit.contain),
                      )
                    : PaintGrid(
                        puzzle: puzzle,
                        painted: _painted,
                        selectedColor: _done ? -1 : _selected,
                        showNumbers: !_done,
                        onCellTouched: _onCellTouched,
                      ),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 30,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: _tip == null
                ? const SizedBox.shrink()
                : Container(
                    key: ValueKey(_tip),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7CC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.carnivalGold,
                        width: 2,
                      ),
                    ),
                    child: Text(
                      _tip!,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF78350F),
                      ),
                    ),
                  ),
          ),
        ),
        if (_done) _buildDoneBar() else _buildPalette(puzzle),
      ],
    );
  }

  Widget _buildProgressRow(double progress) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 22,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: Stack(
                children: [
                  FractionallySizedBox(
                    widthFactor: progress.clamp(0.0, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFFFBBF24),
                            Color(0xFFFDC003),
                            Color(0xFF22C55E),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  Center(
                    child: Text(
                      '${(progress * 100).floor()}%',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0C4A6E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Peek at the original picture.
          _roundButton(
            icon: _peeking ? Icons.visibility_off : Icons.visibility,
            onTap: () => setState(() => _peeking = !_peeking),
            active: _peeking,
          ),
        ],
      ),
    );
  }

  Widget _roundButton({
    required IconData icon,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: active
                ? const [AppColors.carnivalSun, AppColors.carnivalGold]
                : const [
                    Color(0xFFA5F3FC),
                    Color(0xFF00C6FF),
                    Color(0xFF0284C7),
                  ],
          ),
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [
            BoxShadow(color: Color(0xFF0369A1), offset: Offset(0, 3)),
          ],
        ),
        child: Icon(
          icon,
          color: active ? const Color(0xFF78350F) : Colors.white,
          size: 22,
        ),
      ),
    );
  }

  Widget _buildPalette(PaintPuzzle puzzle) {
    return Container(
      height: 96,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: Colors.white, width: 4),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D0284C7),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: puzzle.palette.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) => _buildSwatch(puzzle, i),
      ),
    );
  }

  Widget _buildSwatch(PaintPuzzle puzzle, int i) {
    final color = Color(puzzle.palette[i]);
    final finished = _remaining[i] == 0;
    final selected = i == _selected;
    final onColor = color.computeLuminance() > 0.45
        ? const Color(0xFF111C2D)
        : Colors.white;

    return GestureDetector(
      onTap: finished
          ? null
          : () {
              HapticFeedback.lightImpact();
              setState(() => _selected = i);
            },
      child: Opacity(
        opacity: finished ? 0.45 : 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 52,
              height: 52,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: selected ? 52 : 44,
                  height: selected ? 52 : 44,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected
                          ? AppColors.carnivalGold
                          : const Color(0xFFE2E8F0),
                      width: selected ? 4 : 2,
                    ),
                    boxShadow: selected
                        ? const [
                            BoxShadow(color: Color(0x8CF59E0B), blurRadius: 12),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: finished
                        ? Icon(Icons.check, color: onColor, size: 22)
                        : Text(
                            '${i + 1}',
                            style: TextStyle(
                              color: onColor,
                              fontWeight: FontWeight.w900,
                              fontSize: selected ? 20 : 17,
                            ),
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              finished || selected ? '' : '${_remaining[i]}',
              style: const TextStyle(
                fontSize: 10,
                height: 1.2,
                fontWeight: FontWeight.w800,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDoneBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.carnivalPink,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            ),
            onPressed: _restart,
            icon: const Icon(Icons.refresh, color: Colors.white),
            label: const Text(
              'PAINT AGAIN',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.carnivalLime,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            ),
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.palette, color: Colors.white),
            label: const Text(
              'NEW PICTURE',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
