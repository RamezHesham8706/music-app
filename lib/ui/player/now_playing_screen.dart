import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../../data/models/models.dart';
import '../../playback/playback_controller.dart';
import '../app.dart';
import '../widgets/cover_art.dart';
import 'queue_screen.dart';
import '../../data/lyrics/lyrics.dart';
import '../../data/lyrics/lrc_file.dart';

void openNowPlaying(BuildContext context) {
  Navigator.of(context).push(PageRouteBuilder(
    opaque: true,
    transitionDuration: Tok.coverOpen,
    reverseTransitionDuration: Tok.coverClose,
    pageBuilder: (_, __, ___) => const NowPlayingScreen(),
    transitionsBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(curved),
          child: child,
        ),
      );
    },
  ));
}

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  final ScrollController _scroll = ScrollController();
  double _offset = 0;
  bool _lyricsBusy = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final next = _scroll.offset.clamp(0.0, 200.0);
      if ((next - _offset).abs() > 1) setState(() => _offset = next);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final playback = services.playback;
    final palette = context.palette;
    final types = context.types;
    final layout = context.layout;

    return ListenableBuilder(
      listenable: Listenable.merge([playback, services.store]),
      builder: (context, _) {
        final track = playback.current;
        if (track == null) {
          return Scaffold(
            backgroundColor: palette.background,
            appBar: AppBar(),
            body: EmptyState(
              icon: Icons.music_note_rounded,
              title: context.tr('player.endOfQueue'),
            ),
          );
        }

        // Cover shrinks as the lyrics scroll: 1.7dp of cover per 1dp of scroll.
        final maxCover = math.min(layout.cover, MediaQuery.sizeOf(context).width - 64);
        final coverSize = (maxCover - _offset * 1.7).clamp(56.0, maxCover);
        final lyrics = services.store.lyricsFor(track.id);

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: CoverBackdrop(
            track: track,
            child: SafeArea(
              child: Column(
                children: [
                  _Header(track: track, compact: _offset > 100),
                  Expanded(
                    child: ListView(
                      controller: _scroll,
                      padding: EdgeInsets.symmetric(horizontal: layout.edge),
                      children: [
                        const SizedBox(height: 8),
                        Center(
                          child: CoverArt(
                            track: track,
                            size: coverSize,
                            radius: coverSize > 200 ? Rad.album : Rad.thumb,
                          ),
                        ),
                        SizedBox(height: 24 * (coverSize / maxCover).clamp(0.4, 1.0)),
                        _TitleBlock(track: track, playback: playback),
                        const SizedBox(height: 20),
                        _LyricsArea(
                          track: track,
                          playback: playback,
                          busy: _lyricsBusy,
                          onFetch: () => _fetchLyrics(track),
                        ),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                  _ProgressBar(playback: playback),
                  _Transport(playback: playback),
                  const SizedBox(height: 8),
                  _VolumeRow(playback: playback),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _fetchLyrics(Track track) async {
    final services = AppScope.of(context);
    setState(() => _lyricsBusy = true);
    try {
      final doc = await services.lyrics.lookup(track);
      if (doc != null) {
        await services.store.setLyrics(doc);
      } else if (mounted) {
        _toast(context.tr('player.lyricsNotFound'));
      }
    } finally {
      if (mounted) setState(() => _lyricsBusy = false);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _Header extends StatelessWidget {
  final Track track;
  final bool compact;
  const _Header({required this.track, required this.compact});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    final services = AppScope.of(context);
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (!compact)
                  Text(
                    track.album.isEmpty ? context.tr('player.nowPlaying') : track.album,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: types.caption.copyWith(color: palette.muted),
                  ),
                if (compact)
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: types.secondary.copyWith(
                      color: palette.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_horiz_rounded, color: palette.onSurface),
            color: palette.surfaceHigh,
            onSelected: (value) async {
              switch (value) {
                case 'queue':
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => QueueScreen()),
                  );
                case 'like':
                  await services.store.toggleFavorite(track.id);
                case 'lrc':
                  final file = await pickLrcFile();
                  if (file != null) {
                    final doc = parseLrcFile(file, track.id);
                    if (doc != null) await services.store.setLyrics(doc);
                  }
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'queue', child: Text(context.tr('player.queue'))),
              PopupMenuItem(
                value: 'like',
                child: Text(track.favorite
                    ? context.tr('player.unlike')
                    : context.tr('player.like')),
              ),
              PopupMenuItem(value: 'lrc', child: Text(context.tr('player.loadLrc'))),
            ],
          ),
        ],
      ),
    );
  }
}

class _TitleBlock extends StatelessWidget {
  final Track track;
  final PlaybackController playback;
  const _TitleBlock({required this.track, required this.playback});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    final services = AppScope.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LikeButton(
          active: track.favorite,
          onTap: () => services.store.toggleFavorite(track.id),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                track.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: types.nowPlayingTitle.copyWith(
                  color: palette.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                track.artist.isEmpty ? context.tr('common.unknownArtist') : track.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: types.body.copyWith(color: palette.muted),
              ),
              if (track.isLink && playback.cacheProgress > 0 && playback.cacheProgress < 1)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Icon(Icons.downloading_rounded, size: 14, color: palette.faint),
                      const SizedBox(width: 6),
                      Text(
                        context.tr('link.saving'),
                        style: types.caption.copyWith(color: palette.faint),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LikeButton extends StatefulWidget {
  final bool active;
  final VoidCallback onTap;
  const _LikeButton({required this.active, required this.onTap});

  @override
  State<_LikeButton> createState() => _LikeButtonState();
}

class _LikeButtonState extends State<_LikeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: Tok.likePop,
  );

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      onTap: () {
        _pop.forward(from: 0);
        widget.onTap();
      },
      child: ScaleTransition(
        scale: TweenSequence<double>([
          TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.15), weight: 50),
          TweenSequenceItem(tween: Tween(begin: 1.15, end: 1.0), weight: 50),
        ]).animate(CurvedAnimation(parent: _pop, curve: Curves.easeOut)),
        child: SizedBox(
          width: Tok.touch,
          height: Tok.touch,
          child: Icon(
            widget.active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: widget.active ? palette.accent : palette.muted,
            size: 26,
          ),
        ),
      ),
    );
  }
}

class _LyricsArea extends StatelessWidget {
  final Track track;
  final PlaybackController playback;
  final bool busy;
  final VoidCallback onFetch;
  const _LyricsArea({
    required this.track,
    required this.playback,
    required this.busy,
    required this.onFetch,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    final doc = AppScope.of(context).store.lyricsFor(track.id);

    if (doc == null || doc.lines.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('player.noLyrics'),
            style: types.secondary.copyWith(color: palette.faint),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: busy ? null : onFetch,
                icon: busy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search_rounded, size: 18),
                label: Text(context.tr('player.fetchLyrics')),
                style: TextButton.styleFrom(foregroundColor: palette.accent),
              ),
              TextButton.icon(
                onPressed: () async {
                  final file = await pickLrcFile();
                  if (file == null) return;
                  final doc = parseLrcFile(file, track.id);
                  if (doc != null) {
                    await AppScope.of(context).store.setLyrics(doc);
                  }
                },
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: Text(context.tr('player.loadLrc')),
                style: TextButton.styleFrom(foregroundColor: palette.muted),
              ),
            ],
          ),
        ],
      );
    }

    final index = doc.synced ? lyricIndexAt(doc.lines, playback.position.inMilliseconds) : -1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < doc.lines.length; i++)
          GestureDetector(
            onTap: doc.synced
                ? () => playback.seek(Duration(milliseconds: doc.lines[i].timeMs))
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                doc.lines[i].text,
                style: types.body.copyWith(
                  color: i == index
                      ? palette.onSurface
                      : (index >= 0 && i < index
                          ? palette.faint
                          : palette.muted),
                  fontSize: i == index ? types.body.fontSize! + 4.0 : null,
                  fontWeight: i == index ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ProgressBar extends StatefulWidget {
  final PlaybackController playback;
  const _ProgressBar({required this.playback});

  @override
  State<_ProgressBar> createState() => _ProgressBarState();
}

class _ProgressBarState extends State<_ProgressBar> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    final playback = widget.playback;
    final duration = playback.duration.inMilliseconds.toDouble();
    final position = _dragging ?? playback.position.inMilliseconds.toDouble();
    final max = duration <= 0 ? 1.0 : duration;
    final value = position.clamp(0.0, max).toDouble();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: value,
              max: max,
              onChanged: (v) => setState(() => _dragging = v),
              onChangeEnd: (v) {
                playback.seek(Duration(milliseconds: v.round()));
                setState(() => _dragging = null);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  fmtDuration(Duration(milliseconds: value.round())),
                  style: types.caption.copyWith(color: palette.muted),
                ),
                Text(
                  fmtDuration(Duration(milliseconds: duration.round())),
                  style: types.caption.copyWith(color: palette.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Transport extends StatelessWidget {
  final PlaybackController playback;
  const _Transport({required this.playback});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final services = AppScope.of(context);
    final current = playback.current;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            tooltip: context.tr('player.repeat'),
            onPressed: () {
              final next = switch (playback.repeat) {
                TrackRepeat.off => TrackRepeat.all,
                TrackRepeat.all => TrackRepeat.one,
                TrackRepeat.one => TrackRepeat.off,
              };
              playback.setRepeat(next);
            },
            icon: Icon(
              playback.repeat == TrackRepeat.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              color: playback.repeat == TrackRepeat.off ? palette.muted : palette.accent,
              size: 22,
            ),
          ),
          IconButton(
            tooltip: '-10s',
            onPressed: () => playback.seekBy(-10),
            icon: Icon(Icons.replay_10_rounded, color: palette.onSurface, size: 26),
          ),
          IconButton(
            onPressed: playback.previous,
            icon: Icon(Icons.skip_previous_rounded, color: palette.onSurface, size: 32),
          ),
          _PlayButton(playback: playback),
          IconButton(
            onPressed: playback.next,
            icon: Icon(Icons.skip_next_rounded, color: palette.onSurface, size: 32),
          ),
          IconButton(
            tooltip: '+10s',
            onPressed: () => playback.seekBy(10),
            icon: Icon(Icons.forward_10_rounded, color: palette.onSurface, size: 26),
          ),
          IconButton(
            tooltip: context.tr('player.shuffle'),
            onPressed: () => playback.setShuffle(!playback.shuffle),
            icon: Icon(
              Icons.shuffle_rounded,
              color: playback.shuffle ? palette.accent : palette.muted,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  final PlaybackController playback;
  const _PlayButton({required this.playback});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      onTap: playback.toggle,
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: palette.onSurface,
          shape: BoxShape.circle,
        ),
        child: playback.isLoading
            ? Padding(
                padding: const EdgeInsets.all(20),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: palette.background,
                ),
              )
            : Icon(
                playback.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 34,
                color: palette.background,
              ),
      ),
    );
  }
}

class _VolumeRow extends StatelessWidget {
  final PlaybackController playback;
  const _VolumeRow({required this.playback});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return StatefulBuilder(
      builder: (context, setState) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: [
              Icon(Icons.volume_down_rounded, size: 18, color: palette.muted),
              Expanded(
                child: Slider(
                  value: _volume,
                  onChanged: (v) {
                    setState(() => _volume = v);
                    playback.setVolume(v);
                  },
                ),
              ),
              Icon(Icons.volume_up_rounded, size: 18, color: palette.muted),
            ],
          ),
        );
      },
    );
  }

  static double _volume = 1.0;
}

/// Picks an .lrc file and parses it.
Future<String?> pickLrcFile() async {
  final picked = await FilePickerCompat.pickLrc();
  return picked;
}
