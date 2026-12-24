import 'package:flutter/material.dart';

import '../../../core/constants.dart';
import '../../../models/data.dart';
import '../../../services/asset_check.dart';
import '../../../services/paint_progress_service.dart';
import '../../character_guesser/widgets/carnival_background.dart';
import '../logic/paint_puzzle.dart';
import 'paint_canvas_screen.dart';

/// Paint tab: choose a difficulty and a character to paint by numbers.
class PaintByNumbersScreen extends StatefulWidget {
  final List<Map<String, String>>? allCharacters;

  const PaintByNumbersScreen({super.key, this.allCharacters});

  @override
  State<PaintByNumbersScreen> createState() => _PaintByNumbersScreenState();
}

class _PaintByNumbersScreenState extends State<PaintByNumbersScreen> {
  List<Map<String, String>>? _characters;
  Map<String, int> _progress = {};
  PaintDifficulty _difficulty = PaintDifficulty.easy;
  String _category = 'ALL';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await AssetCheck.init();
    final all = widget.allCharacters ?? CharacterData.getAllCharacters();
    final progress = await PaintProgressService.progressFor(_difficulty);
    if (!mounted) return;
    setState(() {
      _characters = all.where((c) => AssetCheck.exists(c['image'])).toList();
      _progress = progress;
    });
  }

  Future<void> _refreshProgress() async {
    final progress = await PaintProgressService.progressFor(_difficulty);
    if (mounted) setState(() => _progress = progress);
  }

  Future<void> _open(Map<String, String> character) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            PaintCanvasScreen(character: character, difficulty: _difficulty),
      ),
    );
    _refreshProgress();
  }

  @override
  Widget build(BuildContext context) {
    final characters = _characters;
    final categories = [
      'ALL',
      ...{
        for (final c in characters ?? const <Map<String, String>>[])
          ?c['category'],
      },
    ];
    final shown = characters == null
        ? const <Map<String, String>>[]
        : _category == 'ALL'
        ? characters
        : characters.where((c) => c['category'] == _category).toList();
    final doneCount =
        characters?.where((c) => _progress[c['image']] == 100).length ?? 0;

    return CarnivalBackground(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 80, 16, 110),
        child: Column(
          children: [
            _banner(),
            const SizedBox(height: 6),
            Text(
              characters == null
                  ? 'Pick a friend and fill in the colors!'
                  : '$doneCount painted so far • pick a friend!',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                shadows: [
                  Shadow(
                    offset: Offset(0, 2),
                    blurRadius: 4,
                    color: Color(0xFF0284C7),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _difficultyPicker(),
            const SizedBox(height: 12),
            _categoryPills(categories),
            const SizedBox(height: 14),
            if (characters == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(color: Colors.white),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: shown.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.78,
                ),
                itemBuilder: (_, i) => _tile(shown[i]),
              ),
          ],
        ),
      ),
    );
  }

  Widget _banner() {
    return FittedBox(fit: BoxFit.scaleDown, child: _bannerChip());
  }

  Widget _bannerChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: AppColors.carnivalSkyDeep.withValues(alpha: 0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('🎨', style: TextStyle(fontSize: 22)),
          SizedBox(width: 8),
          Text(
            'Paint by Numbers',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: Color(0xFF78350F),
            ),
          ),
          SizedBox(width: 6),
          Text('🖌️', style: TextStyle(fontSize: 22)),
        ],
      ),
    );
  }

  Widget _difficultyPicker() {
    return FittedBox(fit: BoxFit.scaleDown, child: _difficultyRow());
  }

  Widget _difficultyRow() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final d in PaintDifficulty.values)
            GestureDetector(
              onTap: () {
                if (d == _difficulty) return;
                setState(() => _difficulty = d);
                _refreshProgress();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: d == _difficulty
                      ? const LinearGradient(
                          colors: [
                            AppColors.carnivalSun,
                            AppColors.carnivalGold,
                          ],
                        )
                      : null,
                ),
                child: Text(
                  '${d.emoji} ${d.label}',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    color: d == _difficulty
                        ? const Color(0xFF451A03)
                        : AppColors.carnivalSkyDeep,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _categoryPills(List<String> categories) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final cat = categories[i];
          final selected = cat == _category;
          return GestureDetector(
            onTap: () => setState(() => _category = cat),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.carnivalPink
                    : Colors.white.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: Text(
                cat.toUpperCase(),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: selected ? Colors.white : AppColors.carnivalSkyDeep,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _tile(Map<String, String> character) {
    final percent = _progress[character['image']];
    final done = percent == 100;

    return GestureDetector(
      onTap: () => _open(character),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: done ? AppColors.carnivalLime : AppColors.carnivalGold,
            width: 3,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x400284C7),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Image.asset(
                      character['image']!,
                      fit: BoxFit.contain,
                      cacheWidth: 240,
                    ),
                  ),
                  if (done)
                    const Positioned(
                      top: 0,
                      right: 0,
                      child: CircleAvatar(
                        radius: 12,
                        backgroundColor: AppColors.carnivalLime,
                        child: Icon(Icons.check, size: 16, color: Colors.white),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              character['name'] ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0C4A6E),
              ),
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (percent ?? 0) / 100,
                minHeight: 6,
                backgroundColor: const Color(0xFFE0F2FE),
                color: done ? AppColors.carnivalLime : AppColors.carnivalAmber,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
