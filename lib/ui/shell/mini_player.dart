import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/models.dart';
import '../../playback/playback_controller.dart';
import '../player/now_playing_screen.dart';
import '../widgets/cover_art.dart';
import '../../core/i18n/l10n.dart';

/// The bar above the navigation: cover, title, play/pause and a hairline
/// progress line. Tapping it opens Now Playing.
class MiniPlayer extends StatelessWidget {
  final PlaybackController playback;
  final bool wide;
  const MiniPlayer({super.key, required this.playback, this.wide = false});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    final track = playback.current;
    if (track == null) return const SizedBox.shrink();

    final duration = playback.duration.inMilliseconds;
    final progress = duration <= 0
        ? 0.0
        : (playback.position.inMilliseconds / duration).clamp(0.0, 1.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => openNowPlaying(context),
        child: Container(
          height: wide ? Tok.miniPlayerWide : Tok.miniPlayerPhone,
          decoration: BoxDecoration(
            color: palette.surface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(Rad.panel),
            border: Border.all(color: palette.hairline, width: 0.5),
          ),
          padding: EdgeInsets.symmetric(horizontal: wide ? 16 : 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Expanded(
                child: Row(
                  children: [
                    CoverArt(track: track, size: wide ? 56 : 44, radius: Rad.thumb),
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
                              color: palette.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            track.artist.isEmpty ? ' ' : track.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: types.caption.copyWith(color: palette.muted),
                          ),
                        ],
                      ),
                    ),
                    if (wide) ...[
                      IconButton(
                        tooltip: context.tr('player.shuffle'),
                        onPressed: () => playback.setShuffle(!playback.shuffle),
                        icon: Icon(
                          Icons.shuffle_rounded,
                          size: 20,
                          color: playback.shuffle ? palette.accent : palette.muted,
                        ),
                      ),
                      IconButton(
                        onPressed: () => playback.seekBy(-10),
                        icon: const Icon(Icons.replay_10_rounded, size: 22),
                      ),
                    ],
                    IconButton(
                      onPressed: playback.toggle,
                      icon: Icon(
                        playback.playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 28,
                        color: palette.onSurface,
                      ),
                    ),
                    if (wide)
                      IconButton(
                        onPressed: playback.next,
                        icon: const Icon(Icons.skip_next_rounded, size: 24),
                      ),
                    if (!wide)
                      IconButton(
                        onPressed: playback.next,
                        icon: Icon(
                          Icons.skip_next_rounded,
                          size: 24,
                          color: palette.onSurface,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(1),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 2,
                  backgroundColor: palette.onSurface.withValues(alpha: 0.14),
                  valueColor: AlwaysStoppedAnimation(palette.accent),
                ),
              ),
              const SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom navigation on phones: three destinations, accent for the active one.
class AppBottomNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;
  const AppBottomNav({super.key, required this.index, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    final items = [
      (Icons.home_rounded, context.tr('nav.home')),
      (Icons.search_rounded, context.tr('nav.search')),
      (Icons.library_music_rounded, context.tr('nav.library')),
    ];
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: InkWell(
                onTap: () => onChanged(i),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      items[i].$1,
                      size: 22,
                      color: i == index ? palette.accent : palette.muted,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      items[i].$2,
                      style: types.caption.copyWith(
                        color: i == index ? palette.accent : palette.muted,
                        fontWeight: i == index ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Sidebar for tablet and desktop widths, following the addendum's breakpoints.
class AppSidebar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;
  final List<Playlist> playlists;
  final VoidCallback onSettings;
  final ValueChanged<Playlist> onPlaylistTap;
  final bool compact;

  const AppSidebar({
    super.key,
    required this.index,
    required this.onChanged,
    required this.playlists,
    required this.onSettings,
    required this.onPlaylistTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    final items = [
      (Icons.home_rounded, context.tr('nav.home')),
      (Icons.search_rounded, context.tr('nav.search')),
      (Icons.library_music_rounded, context.tr('nav.library')),
    ];
    return Container(
      width: compact ? 72 : 312,
      color: palette.background,
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(compact ? 8 : 24, 24, compact ? 8 : 24, 16),
              child: compact
                  ? Icon(Icons.graphic_eq_rounded, color: palette.accent, size: 26)
                  : Text(
                      'Music',
                      style: types.screenTitle.copyWith(
                        color: palette.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
            for (var i = 0; i < items.length; i++)
              _SidebarItem(
                icon: items[i].$1,
                label: items[i].$2,
                selected: i == index,
                compact: compact,
                onTap: () => onChanged(i),
              ),
            const SizedBox(height: 16),
            if (!compact) ...[
              Divider(color: palette.hairline, height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Text(
                  context.tr('library.playlists'),
                  style: types.caption.copyWith(
                    color: palette.faint,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  itemCount: playlists.length,
                  itemBuilder: (context, i) {
                    final pl = playlists[i];
                    return InkWell(
                      onTap: () => onPlaylistTap(pl),
                      borderRadius: BorderRadius.circular(Rad.thumb),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                pl.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: types.secondary.copyWith(color: palette.onSurface),
                              ),
                            ),
                            Text(
                              '${pl.trackIds.length}',
                              style: types.caption.copyWith(color: palette.faint),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ] else
              const Spacer(),
            IconButton(
              onPressed: onSettings,
              tooltip: context.tr('settings.title'),
              icon: Icon(Icons.settings_outlined, color: palette.muted),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    final color = selected ? palette.onSurface : palette.muted;
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 48,
        padding: EdgeInsets.symmetric(horizontal: compact ? 24 : 24),
        child: Row(
          children: [
            Icon(icon, size: 22, color: color),
            if (!compact) ...[
              const SizedBox(width: 16),
              Text(
                label,
                style: types.body.copyWith(
                  color: color,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
