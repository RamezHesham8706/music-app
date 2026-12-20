import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/models.dart';
import '../../data/store/app_store.dart';
import '../app.dart';
import '../library/library_screen.dart';
import '../player/now_playing_screen.dart';
import '../playlists/playlist_screen.dart';
import '../podcasts/podcasts_screen.dart';
import '../settings/settings_screen.dart';
import '../widgets/cover_art.dart';
import '../widgets/dialogs.dart';
import '../widgets/media_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _filter = 'all';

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
        final recent = store.recentlyPlayed;
        final playlists = store.playlists;
        final shows = store.shows;
        final mostPlayed = store.mostPlayed.take(6).toList();
        final albums = store.albums;
        final isEmpty = store.trackCount == 0 && shows.isEmpty;
        final cardSize = layout.isPhone
            ? (layout.width - 2 * layout.edge - layout.groupGap) / 2
            : layout.hasRightBar
                ? 180.0
                : 200.0;

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(layout.edge, 16, layout.edge, 0),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _greeting(context),
                            style: types.display.copyWith(
                              color: palette.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('link.add'),
                      onPressed: () => showAddLinkDialog(context),
                      icon: const Icon(Icons.add_link_rounded),
                    ),
                    IconButton(
                      tooltip: context.tr('library.import'),
                      onPressed: () => showImportSheet(context),
                      icon: const Icon(Icons.add_rounded),
                    ),
                    IconButton(
                      tooltip: context.tr('settings.title'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SettingsScreen()),
                      ),
                      icon: const Icon(Icons.settings_outlined),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(layout.edge, 16, 0, 0),
              sliver: SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final entry in [
                        ('all', context.tr('search.all')),
                        ('music', context.tr('search.music')),
                        ('podcasts', context.tr('search.podcasts')),
                        ('files', context.tr('search.files')),
                        ('links', context.tr('search.links')),
                      ]) ...[
                        AppChip(
                          label: entry.$2,
                          selected: _filter == entry.$1,
                          onTap: () => setState(() => _filter = entry.$1),
                        ),
                        const SizedBox(width: 8),
                      ],
                      SizedBox(width: layout.edge),
                    ],
                  ),
                ),
              ),
            ),
            if (isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.graphic_eq_rounded,
                  title: context.tr('home.empty.title'),
                  body: context.tr('home.empty.body'),
                  action: FilledButton.icon(
                    onPressed: () => showImportSheet(context),
                    icon: const Icon(Icons.library_add_rounded, size: 18),
                    label: Text(context.tr('library.import')),
                  ),
                ),
              )
            else ...[
              if (recent.isNotEmpty && _filter != 'podcasts')
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(layout.edge, layout.sectionGap, layout.edge, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SectionHeader(title: context.tr('home.jumpBackIn')),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final columns = constraints.maxWidth > 560 ? 3 : 2;
                            final width =
                                (constraints.maxWidth - (columns - 1) * layout.groupGap) /
                                    columns;
                            return Wrap(
                              spacing: layout.groupGap,
                              runSpacing: layout.groupGap,
                              children: [
                                for (final track in recent.take(columns * 2))
                                  SizedBox(
                                    width: width,
                                    child: CompactCard(
                                      track: track,
                                      onTap: () async {
                                        await services.playback
                                            .playTrack(track, queue: recent);
                                        if (context.mounted) openNowPlaying(context);
                                      },
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              if (albums.isNotEmpty && (_filter == 'all' || _filter == 'music' || _filter == 'files'))
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(layout.edge, layout.sectionGap, 0, 0),
                  sliver: SliverToBoxAdapter(
                    child: Shelf(
                      title: context.tr('home.recentlyPlayed'),
                      cardSize: cardSize,
                      actionLabel: context.tr('home.seeAll'),
                      onAction: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const LibraryScreen(initialTab: 1)),
                      ),
                      children: [
                        for (final album in albums.take(12))
                          MediaCard(
                            title: album.title,
                            subtitle: album.artist.isEmpty
                                ? context.tr('common.songs').replaceAll(
                                      '{n}',
                                      '${album.tracks.length}',
                                    )
                                : album.artist,
                            artPath: album.artPath,
                            artUrl: album.artUrl,
                            seed: album.id,
                            size: cardSize,
                            onTap: () async {
                              await services.playback.playQueue(album.tracks);
                              if (context.mounted) openNowPlaying(context);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              if (playlists.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(layout.edge, layout.sectionGap, 0, 0),
                  sliver: SliverToBoxAdapter(
                    child: Shelf(
                      title: context.tr('home.yourPlaylists'),
                      cardSize: cardSize,
                      children: [
                        for (final pl in playlists)
                          MediaCard(
                            title: pl.name,
                            subtitle: context
                                .tr('common.songs')
                                .replaceAll('{n}', '${pl.trackIds.length}'),
                            seed: pl.id,
                            size: cardSize,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => PlaylistScreen(playlistId: pl.id),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (shows.isNotEmpty && _filter != 'files' && _filter != 'links')
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(layout.edge, layout.sectionGap, 0, 0),
                  sliver: SliverToBoxAdapter(
                    child: Shelf(
                      title: context.tr('home.yourPodcasts'),
                      cardSize: cardSize,
                      actionLabel: context.tr('pod.addFeed'),
                      onAction: () => showAddPodcastDialog(context),
                      children: [
                        for (final show in shows)
                          MediaCard(
                            title: show.title,
                            subtitle: show.author,
                            artUrl: show.imageUrl,
                            seed: show.id,
                            size: cardSize,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ShowScreen(showId: show.id),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (mostPlayed.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(layout.edge, layout.sectionGap, layout.edge, 32),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SectionHeader(title: context.tr('home.mostPlayed')),
                        for (final track in mostPlayed)
                          TrackRow(
                            track: track,
                            onTap: () async {
                              await services.playback.playTrack(track, queue: mostPlayed);
                              if (context.mounted) openNowPlaying(context);
                            },
                            onLongPress: () => showTrackMenu(context, track),
                          ),
                      ],
                    ),
                  ),
                )
              else
                const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ],
        );
      },
    );
  }

  String _greeting(BuildContext context) {
    final hour = DateTime.now().hour;
    if (hour < 12) return context.tr('home.morning');
    if (hour < 18) return context.tr('home.afternoon');
    return context.tr('home.evening');
  }
}
