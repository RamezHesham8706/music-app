import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/models.dart';
import '../app.dart';
import '../player/now_playing_screen.dart';
import '../playlists/playlist_screen.dart';
import '../widgets/cover_art.dart';
import '../widgets/dialogs.dart';
import '../widgets/media_card.dart';
import '../../data/store/app_store.dart';
import '../podcasts/podcasts_screen.dart';

/// Everything you own, split by kind.
class LibraryScreen extends StatefulWidget {
  final int initialTab;
  const LibraryScreen({super.key, this.initialTab = 0});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs =
      TabController(length: 6, vsync: this, initialIndex: widget.initialTab);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final store = services.store;
    final layout = context.layout;
    final palette = context.palette;
    final types = context.types;

    final labels = [
      context.tr('library.songs'),
      context.tr('library.albums'),
      context.tr('library.artists'),
      context.tr('library.playlists'),
      context.tr('library.podcasts'),
      context.tr('library.downloads'),
    ];

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final songs = store.tracks
            .where((t) => !t.isPodcast)
            .toList()
          ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        final albums = store.albums;
        final artists = store.artists;
        final playlists = store.playlists;
        final shows = store.shows;
        final downloads = store.tracks.where((t) => t.cacheKey != null).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(layout.edge, 16, layout.edge, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('nav.library'),
                      style: types.display.copyWith(color: palette.onSurface),
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('library.playlists'),
                    onPressed: () async {
                      final name = await showCreatePlaylistDialog(context);
                      if (name != null && name.isNotEmpty) {
                        await store.createPlaylist(name);
                      }
                    },
                    icon: const Icon(Icons.playlist_add_rounded),
                  ),
                  IconButton(
                    tooltip: context.tr('library.import'),
                    onPressed: () => showImportSheet(context),
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: palette.accent,
              dividerColor: palette.hairline,
              labelColor: palette.onSurface,
              unselectedLabelColor: palette.muted,
              labelStyle: types.secondary.copyWith(fontWeight: FontWeight.w600),
              unselectedLabelStyle: types.secondary,
              tabs: [for (final label in labels) Tab(text: label, height: 44)],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _TrackList(
                    tracks: songs,
                    emptyLabel: context.tr('library.empty'),
                  ),
                  _AlbumGrid(albums: albums),
                  _ArtistGrid(artists: artists),
                  _PlaylistList(playlists: playlists),
                  _ShowList(shows: shows),
                  _TrackList(
                    tracks: downloads,
                    emptyLabel: context.tr('library.empty'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TrackList extends StatelessWidget {
  final List<Track> tracks;
  final String emptyLabel;
  const _TrackList({required this.tracks, required this.emptyLabel});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final layout = context.layout;
    if (tracks.isEmpty) {
      return EmptyState(
        icon: Icons.music_note_rounded,
        title: emptyLabel,
        body: context.tr('library.emptyBody'),
        action: FilledButton.icon(
          onPressed: () => showImportSheet(context),
          icon: const Icon(Icons.library_add_rounded, size: 18),
          label: Text(context.tr('library.import')),
        ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(layout.edge, 8, layout.edge, 32),
      itemCount: tracks.length,
      itemBuilder: (context, i) {
        final track = tracks[i];
        return TrackRow(
          track: track,
          onTap: () async {
            await services.playback.playQueue(tracks, startIndex: i);
            if (context.mounted) openNowPlaying(context);
          },
          onLongPress: () => showTrackMenu(context, track),
        );
      },
    );
  }
}

class _AlbumGrid extends StatelessWidget {
  final List<AlbumGroup> albums;
  const _AlbumGrid({required this.albums});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final layout = context.layout;
    if (albums.isEmpty) {
      return EmptyState(
        icon: Icons.album_rounded,
        title: context.tr('library.empty'),
      );
    }
    final columns = layout.columnsFor(180, max: layout.isPhone ? 3 : 5);
    final width = (layout.width - 2 * layout.edge - (columns - 1) * layout.groupGap) / columns;
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(layout.edge, 16, layout.edge, 32),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: layout.groupGap,
        mainAxisSpacing: layout.groupGap,
        childAspectRatio: width / (width + 78),
      ),
      itemCount: albums.length,
      itemBuilder: (context, i) {
        final album = albums[i];
        return MediaCard(
          title: album.title,
          subtitle: album.artist.isEmpty
              ? context.tr('common.songs').replaceAll('{n}', '${album.tracks.length}')
              : album.artist,
          artPath: album.artPath,
          artUrl: album.artUrl,
          seed: album.id,
          size: width,
          onTap: () async {
            await services.playback.playQueue(album.tracks);
            if (context.mounted) openNowPlaying(context);
          },
        );
      },
    );
  }
}

class _ArtistGrid extends StatelessWidget {
  final List<ArtistGroup> artists;
  const _ArtistGrid({required this.artists});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final layout = context.layout;
    if (artists.isEmpty) {
      return EmptyState(
        icon: Icons.person_rounded,
        title: context.tr('library.empty'),
      );
    }
    final columns = layout.columnsFor(160, max: layout.isPhone ? 3 : 6);
    final width = (layout.width - 2 * layout.edge - (columns - 1) * layout.groupGap) / columns;
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(layout.edge, 16, layout.edge, 32),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: layout.groupGap,
        mainAxisSpacing: layout.groupGap,
        childAspectRatio: width / (width + 78),
      ),
      itemCount: artists.length,
      itemBuilder: (context, i) {
        final artist = artists[i];
        return MediaCard(
          title: artist.name.isEmpty ? context.tr('common.unknownArtist') : artist.name,
          subtitle: context.tr('common.songs').replaceAll('{n}', '${artist.tracks.length}'),
          artPath: artist.artPath,
          artUrl: artist.artUrl,
          seed: artist.name,
          size: width,
          round: true,
          onTap: () async {
            await services.playback.playQueue(artist.tracks);
            if (context.mounted) openNowPlaying(context);
          },
        );
      },
    );
  }
}

class _PlaylistList extends StatelessWidget {
  final List<Playlist> playlists;
  const _PlaylistList({required this.playlists});

  @override
  Widget build(BuildContext context) {
    final layout = context.layout;
    final types = context.types;
    final palette = context.palette;
    if (playlists.isEmpty) {
      return EmptyState(
        icon: Icons.queue_music_rounded,
        title: context.tr('library.empty'),
        action: FilledButton(
          onPressed: () async {
            final name = await showCreatePlaylistDialog(context);
            if (name != null && name.isNotEmpty) {
              await AppScope.of(context).store.createPlaylist(name);
            }
          },
          child: Text(context.tr('library.playlists')),
        ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(layout.edge, 8, layout.edge, 32),
      itemCount: playlists.length,
      itemBuilder: (context, i) {
        final pl = playlists[i];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CoverArt(seed: pl.id, size: 48, radius: Rad.thumb),
          title: Text(pl.name, style: types.body.copyWith(color: palette.onSurface)),
          subtitle: Text(
            context.tr('common.songs').replaceAll('{n}', '${pl.trackIds.length}'),
            style: types.caption.copyWith(color: palette.muted),
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => PlaylistScreen(playlistId: pl.id)),
          ),
        );
      },
    );
  }
}

class _ShowList extends StatelessWidget {
  final List<Show> shows;
  const _ShowList({required this.shows});

  @override
  Widget build(BuildContext context) {
    final layout = context.layout;
    final types = context.types;
    final palette = context.palette;
    if (shows.isEmpty) {
      return EmptyState(
        icon: Icons.podcasts_rounded,
        title: context.tr('pod.empty'),
        body: context.tr('pod.emptyBody'),
        action: FilledButton(
          onPressed: () => showAddPodcastDialog(context),
          child: Text(context.tr('pod.addFeed')),
        ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(layout.edge, 8, layout.edge, 32),
      itemCount: shows.length,
      itemBuilder: (context, i) {
        final show = shows[i];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CoverArt(url: show.imageUrl, seed: show.id, size: 48, radius: Rad.thumb),
          title: Text(
            show.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: types.body.copyWith(color: palette.onSurface),
          ),
          subtitle: Text(
            show.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: types.caption.copyWith(color: palette.muted),
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => ShowScreen(showId: show.id)),
          ),
        );
      },
    );
  }
}
