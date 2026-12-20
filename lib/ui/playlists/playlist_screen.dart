import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../app.dart';
import '../player/now_playing_screen.dart';
import '../widgets/cover_art.dart';
import '../widgets/dialogs.dart';
import '../widgets/media_card.dart';

class PlaylistScreen extends StatelessWidget {
  final String playlistId;
  const PlaylistScreen({super.key, required this.playlistId});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final store = services.store;
    final layout = context.layout;
    final palette = context.palette;
    final types = context.types;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final playlist = store.playlist(playlistId);
        final tracks = store.tracksOfPlaylist(playlistId);
        return Scaffold(
          backgroundColor: palette.background,
          appBar: AppBar(
            actions: [
              if (playlist != null) ...[
                IconButton(
                  tooltip: context.tr('common.save'),
                  onPressed: () async {
                    final name = await showCreatePlaylistDialog(context);
                    if (name != null && name.isNotEmpty) {
                      await store.renamePlaylist(playlist.id, name);
                    }
                  },
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: context.tr('common.delete'),
                  onPressed: () async {
                    await store.deletePlaylist(playlist.id);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ],
          ),
          body: playlist == null
              ? EmptyState(
                  icon: Icons.queue_music_rounded,
                  title: context.tr('library.empty'),
                )
              : CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: layout.edge),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            CoverArt(seed: playlist.id, size: 120, radius: Rad.album),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    playlist.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: types.screenTitle
                                        .copyWith(color: palette.onSurface),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    context
                                        .tr('common.songs')
                                        .replaceAll('{n}', '${tracks.length}'),
                                    style: types.caption.copyWith(color: palette.muted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(layout.edge, 16, layout.edge, 8),
                        child: Row(
                          children: [
                            FilledButton.icon(
                              onPressed: tracks.isEmpty
                                  ? null
                                  : () async {
                                      await services.playback.playQueue(tracks);
                                      if (context.mounted) openNowPlaying(context);
                                    },
                              icon: const Icon(Icons.play_arrow_rounded, size: 20),
                              label: Text(context.tr('player.nowPlaying')),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: tracks.isEmpty
                                  ? null
                                  : () async {
                                      await services.playback
                                          .playQueue(tracks, shuffle: true);
                                      if (context.mounted) openNowPlaying(context);
                                    },
                              icon: const Icon(Icons.shuffle_rounded, size: 18),
                              label: Text(context.tr('player.shuffle')),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (tracks.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: EmptyState(
                          icon: Icons.music_note_rounded,
                          title: context.tr('library.empty'),
                          body: context.tr('library.emptyBody'),
                        ),
                      )
                    else
                      SliverReorderableList(
                        itemCount: tracks.length,
                        onReorder: (from, to) {
                          if (to > from) to -= 1;
                          store.reorderPlaylist(playlist.id, from, to);
                        },
                        itemBuilder: (context, i) {
                          final track = tracks[i];
                          return Padding(
                            key: ValueKey(track.id),
                            padding: EdgeInsets.symmetric(horizontal: layout.edge),
                            child: TrackRow(
                              track: track,
                              onTap: () async {
                                await services.playback.playQueue(tracks, startIndex: i);
                                if (context.mounted) openNowPlaying(context);
                              },
                              onLongPress: () => showTrackMenu(context, track),
                              trailing: IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () =>
                                    store.removeFromPlaylist(playlist.id, track.id),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
        );
      },
    );
  }
}
