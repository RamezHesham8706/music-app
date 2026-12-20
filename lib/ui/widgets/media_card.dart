import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../../data/models/models.dart';
import 'cover_art.dart';

/// One card in a horizontal shelf: cover, title, second line.
class MediaCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Track? track;
  final String? artPath;
  final String? artUrl;
  final String seed;
  final double size;
  final VoidCallback? onTap;
  final bool round;

  const MediaCard({
    super.key,
    required this.title,
    this.subtitle,
    this.track,
    this.artPath,
    this.artUrl,
    this.seed = '',
    required this.size,
    this.onTap,
    this.round = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Rad.album),
      child: SizedBox(
        width: size,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(round ? size / 2 : Rad.album),
              child: CoverArt(
                track: track,
                path: artPath,
                url: artUrl,
                seed: seed,
                size: size,
                radius: round ? size / 2 : Rad.album,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: types.cardTitle.copyWith(color: palette.onSurface),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: types.caption.copyWith(color: palette.muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Compact card used by "jump back in": cover on one side, title on the other.
class CompactCard extends StatelessWidget {
  final Track track;
  final VoidCallback? onTap;
  final bool playing;
  const CompactCard({super.key, required this.track, this.onTap, this.playing = false});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Rad.album),
      child: Container(
        height: 64,
        decoration: BoxDecoration(
          color: palette.onSurface.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(Rad.album),
        ),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(
                  track.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: types.secondary.copyWith(
                    color: palette.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 64,
              height: 64,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CoverArt(track: track, size: 64, radius: 0),
                  if (playing)
                    Center(
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: palette.background.withValues(alpha: 0.65),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.pause_rounded,
                          size: 16,
                          color: palette.onSurface,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thin row: cover, title and second line, optional trailing widget.
class TrackRow extends StatelessWidget {
  final Track track;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;
  final bool selected;
  final String? overrideSubtitle;
  const TrackRow({
    super.key,
    required this.track,
    this.onTap,
    this.onLongPress,
    this.trailing,
    this.selected = false,
    this.overrideSubtitle,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    final subtitle = overrideSubtitle ??
        [
          if (track.artist.isNotEmpty) track.artist,
          if (track.durationMs > 0) fmtMillis(track.durationMs),
        ].join(' · ');
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: SizedBox(
        height: context.layout.rowHeight,
        child: Row(
          children: [
            CoverArt(track: track, size: 44, radius: Rad.thumb),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: types.body.copyWith(
                      color: selected ? palette.accent : palette.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: types.caption.copyWith(color: palette.muted),
                    ),
                  ],
                ],
              ),
            ),
            if (track.favorite)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(Icons.favorite_rounded, size: 14, color: palette.accent),
              ),
            if (track.cacheKey != null)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(Icons.offline_pin_rounded, size: 14, color: palette.faint),
              ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

/// Horizontal shelf that keeps its own scroll position.
class Shelf extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final List<Widget> children;
  final double cardSize;

  const Shelf({
    super.key,
    required this.title,
    required this.children,
    required this.cardSize,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: title, actionLabel: actionLabel, onAction: onAction),
        SizedBox(
          height: cardSize + 78,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: children.length,
            separatorBuilder: (_, __) => const SizedBox(width: Tok.group),
            itemBuilder: (context, i) => children[i],
          ),
        ),
      ],
    );
  }
}
