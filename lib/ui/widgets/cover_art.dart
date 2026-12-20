import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/models.dart';

/// Album art: the real image when there is one, otherwise a generated cover in
/// the style of the app's own artwork (circles, bars or waves), seeded by the
/// track so it stays the same every time.
class CoverArt extends StatelessWidget {
  final Track? track;
  final String? path;
  final String? url;
  final double size;
  final double radius;
  final String seed;
  final BoxFit fit;

  const CoverArt({
    super.key,
    this.track,
    this.path,
    this.url,
    required this.size,
    this.radius = Rad.album,
    this.seed = '',
    this.fit = BoxFit.cover,
  });

  String? get _resolvedPath => path ?? track?.artPath;
  String? get _resolvedUrl => url ?? track?.artUrl;
  String get _seed => seed.isNotEmpty
      ? seed
      : (track?.albumId.isNotEmpty == true
          ? track!.albumId
          : (track?.id ?? 'default'));

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final localPath = _resolvedPath;
    Widget child;
    if (localPath != null && File(localPath).existsSync()) {
      child = Image.file(
        File(localPath),
        width: size,
        height: size,
        fit: fit,
        errorBuilder: (_, __, ___) => GeneratedCover(seed: _seed, size: size),
      );
    } else if (_resolvedUrl != null) {
      child = CachedNetworkImage(
        imageUrl: _resolvedUrl!,
        width: size,
        height: size,
        fit: fit,
        placeholder: (_, __) => GeneratedCover(seed: _seed, size: size),
        errorWidget: (_, __, ___) => GeneratedCover(seed: _seed, size: size),
      );
    } else {
      child = GeneratedCover(seed: _seed, size: size);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: ColoredBox(color: palette.surfaceHigh, child: child),
      ),
    );
  }
}

/// Procedural artwork in the app's visual language.
class GeneratedCover extends StatelessWidget {
  final String seed;
  final double size;
  const GeneratedCover({super.key, required this.seed, required this.size});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    var hash = 0;
    for (final unit in seed.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return CustomPaint(
      size: Size.square(size),
      painter: _CoverPainter(
        seed: hash,
        base: palette.surfaceHigh,
        ink: palette.accent,
        deep: palette.primary,
        light: palette.onSurface,
      ),
    );
  }
}

class _CoverPainter extends CustomPainter {
  final int seed;
  final Color base;
  final Color ink;
  final Color deep;
  final Color light;

  _CoverPainter({
    required this.seed,
    required this.base,
    required this.ink,
    required this.deep,
    required this.light,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final motif = seed % 3;
    final background = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color.lerp(base, deep, 0.45)!, Color.lerp(base, deep, 0.9)!],
      ).createShader(rect);
    canvas.drawRect(rect, background);

    final center = rect.center;
    switch (motif) {
      case 0:
        final ring = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.shortestSide * 0.006
          ..color = ink.withValues(alpha: 0.55);
        for (var i = 1; i <= 5; i++) {
          canvas.drawCircle(center, size.shortestSide * (0.08 + i * 0.09), ring);
        }
        canvas.drawCircle(
          center,
          size.shortestSide * 0.20,
          Paint()..color = ink.withValues(alpha: 0.9),
        );
      case 1:
        final barCount = 4;
        final barWidth = size.width * 0.13;
        final gap = size.width * 0.06;
        final totalWidth = barCount * barWidth + (barCount - 1) * gap;
        var x = (size.width - totalWidth) / 2;
        for (var i = 0; i < barCount; i++) {
          final height = size.height * (0.28 + ((seed >> (i * 3)) & 7) / 16);
          final top = (size.height - height) / 2;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, top, barWidth, height),
              Radius.circular(barWidth * 0.28),
            ),
            Paint()..color = Color.lerp(ink, deep, i / 6)!.withValues(alpha: 0.92),
          );
          x += barWidth + gap;
        }
      default:
        final wave = Path();
        final amplitude = size.height * 0.055;
        for (var i = 0; i <= 60; i++) {
          final x = size.width * i / 60;
          final y = center.dy + math.sin(i / 6 + seed % 7) * amplitude;
          if (i == 0) {
            wave.moveTo(x, y);
          } else {
            wave.lineTo(x, y);
          }
        }
        canvas.drawPath(
          wave,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = size.shortestSide * 0.008
            ..color = ink.withValues(alpha: 0.8),
        );
        canvas.drawPath(
          wave.shift(Offset(0, size.height * 0.07)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = size.shortestSide * 0.008
            ..color = ink.withValues(alpha: 0.35),
        );
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: size.shortestSide * 0.30),
          math.pi,
          math.pi,
          true,
          Paint()..color = light.withValues(alpha: 0.14),
        );
    }
  }

  @override
  bool shouldRepaint(covariant _CoverPainter old) =>
      old.seed != seed || old.base != base || old.ink != ink;
}

/// Small helper for a blurred, darkened cover used behind Now Playing.
class CoverBackdrop extends StatelessWidget {
  final Track? track;
  final Widget child;
  const CoverBackdrop({super.key, required this.track, required this.child});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final path = track?.artPath;
    final url = track?.artUrl;
    final hasArt = (path != null && File(path).existsSync()) || url != null;
    Widget image;
    if (path != null && File(path).existsSync()) {
      image = Image.file(File(path), fit: BoxFit.cover);
    } else if (url != null) {
      image = CachedNetworkImage(imageUrl: url, fit: BoxFit.cover);
    } else {
      image = const SizedBox.shrink();
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: palette.background),
        if (hasArt)
          Opacity(
            opacity: 0.35,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
              child: image,
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                palette.background.withValues(alpha: 0.35),
                palette.background.withValues(alpha: 0.85),
                palette.background,
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// A palette-coloured chip used for filters and source labels.
class AppChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  const AppChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Rad.pill),
      child: Container(
        constraints: const BoxConstraints(minHeight: Tok.touch),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? palette.onSurface : palette.onSurface.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(Rad.pill),
        ),
        child: Center(
          child: Text(
            label,
            style: types.secondary.copyWith(
              color: selected ? palette.background : palette.onSurface,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// Section header: title on one side, optional "see all" on the other.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    return Padding(
      padding: EdgeInsets.only(bottom: context.layout.titleGap),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: types.sectionTitle.copyWith(color: palette.onSurface),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: palette.muted,
                minimumSize: const Size(0, Tok.touch),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(actionLabel!, style: types.secondary.copyWith(color: palette.muted)),
            ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: palette.faint),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: types.sectionTitle.copyWith(color: palette.onSurface),
            ),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(
                body!,
                textAlign: TextAlign.center,
                style: types.body.copyWith(color: palette.muted),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 20),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
