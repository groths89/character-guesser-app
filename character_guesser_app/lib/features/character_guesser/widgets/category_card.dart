import 'package:flutter/material.dart';
import '../../../models/game_category.dart';
import '../../../core/constants.dart';

class CategoryCard extends StatelessWidget {
  /// Every card is exactly this tall, whatever the category name.
  static const double height = 220;

  final GameCategory category;
  final VoidCallback onTap;
  final Color shadowColor;
  final Color borderColor;
  final List<Color> gradientColors;

  const CategoryCard({
    super.key,
    required this.category,
    required this.onTap,
    required this.shadowColor,
    required this.borderColor,
    required this.gradientColors,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: borderColor, width: 4),
          boxShadow: [
            BoxShadow(
              color: shadowColor,
              offset: const Offset(0, 10),
              blurRadius: 0,
            ),
            BoxShadow(
              color: shadowColor.withValues(alpha: 0.3),
              offset: const Offset(0, 18),
              blurRadius: 20,
            ),
          ],
        ),
        padding: const EdgeInsets.all(10),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradientColors,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: _buildContent(),
        ),
      ),
    );
  }

  Widget _buildPosterImage({required double size}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 4),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4)),
        ],
      ),
      child: ClipOval(
        child: Image.asset(
          category.image,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            // Fallback icon if image path is invalid or missing from pubspec.yaml
            return Container(
              color: AppColors.carnivalGold,
              child: const Icon(
                Icons.movie_creation_outlined,
                size: 36,
                color: Color(0xFF451A03),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildContent() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Category Poster Badge
        _buildPosterImage(size: 76),
        const SizedBox(height: 8),
        // Title: always a two-line-tall box; long names shrink to fit
        _FitTitle(
          text: category.title,
          height: 48,
          style: const TextStyle(
            fontFamily: 'Rubik',
            fontSize: 20,
            fontWeight: FontWeight.w900,
            height: 1.1,
            color: Colors.white,
            shadows: [
              Shadow(
                offset: Offset(0, 2),
                blurRadius: 4,
                color: Colors.black45,
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        // Tag Badges
        _buildBadge(
          '${category.characters.length} Items',
          AppColors.carnivalSun,
          const Color(0xFF451A03),
        ),
      ],
    );
  }

  Widget _buildBadge(String label, Color bg, Color textColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: const [
          BoxShadow(color: Colors.black12, offset: Offset(0, 3)),
        ],
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 10,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

/// A title that fits a fixed box: up to two lines, never splitting a word,
/// shrinking the font until it fits.
class _FitTitle extends StatelessWidget {
  final String text;
  final TextStyle style;
  final double height;

  const _FitTitle({
    required this.text,
    required this.style,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    // Measure with the same merged style the Text widget will draw with
    // (the theme adds things like letter spacing).
    final drawn = DefaultTextStyle.of(context).style.merge(style);
    return LayoutBuilder(
      builder: (context, constraints) {
        var size = style.fontSize ?? 20;
        final width = constraints.maxWidth - 2; // small safety margin
        while (size > 10 && !_fits(drawn, size, width, scaler)) {
          size -= 1;
        }
        return SizedBox(
          height: height,
          width: double.infinity,
          child: Center(
            child: Text(
              text,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(fontSize: size),
            ),
          ),
        );
      },
    );
  }

  bool _fits(TextStyle base, double size, double width, TextScaler scaler) {
    final s = base.copyWith(fontSize: size);
    // Each word must fit on a line by itself...
    for (final word in text.split(RegExp(r'\s+'))) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: s),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (painter.width > width) return false;
    }
    // ...and the whole title must fit in two lines within the box.
    final painter = TextPainter(
      text: TextSpan(text: text, style: s),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      textScaler: scaler,
      maxLines: 2,
    )..layout(maxWidth: width);
    return !painter.didExceedMaxLines && painter.height <= height;
  }
}
