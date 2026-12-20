import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/library/link_importer.dart';
import '../../data/library/local_importer.dart';
import '../../data/models/models.dart';
import '../app.dart';
import 'cover_art.dart';

/// Paste one or more links. Plays instantly and caches as it plays.
Future<void> showAddLinkDialog(BuildContext context) async {
  final controller = TextEditingController();
  final services = AppScope.of(context);
  var busy = false;

  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final palette = context.palette;
        return AlertDialog(
          title: Text(context.tr('link.add')),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.tr('link.paste'),
                  style: context.types.body.copyWith(color: palette.muted),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  minLines: 3,
                  maxLines: 6,
                  autofocus: true,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(hintText: context.tr('link.hint')),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(context).pop(),
              child: Text(context.tr('common.cancel')),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setState(() => busy = true);
                      final results = await services.links.addFromText(controller.text);
                      if (!context.mounted) return;
                      Navigator.of(context).pop();
                      final ok = results.where((r) => r.ok).toList();
                      final failed = results.where((r) => !r.ok).length;
                      final messenger = ScaffoldMessenger.of(context);
                      if (ok.isNotEmpty) {
                        messenger.showSnackBar(
                          SnackBar(content: Text(context.tr('link.added'))),
                        );
                        final first = ok.first.track;
                        if (first != null) {
                          await services.playback.playTrack(first);
                        }
                      } else if (failed > 0) {
                        messenger.showSnackBar(
                          SnackBar(content: Text(context.tr('link.invalid'))),
                        );
                      }
                    },
              child: Text(context.tr('common.ok')),
            ),
          ],
        );
      },
    ),
  );
}

/// Search the podcast directory or paste a feed link.
Future<void> showAddPodcastDialog(BuildContext context) async {
  final controller = TextEditingController();
  final services = AppScope.of(context);
  List<PodcastSearchResultLike> results = const [];
  var busy = false;
  var searched = false;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.palette.surface,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final palette = context.palette;
        final types = context.types;
        final media = MediaQuery.viewInsetsOf(context);
        return Padding(
          padding: EdgeInsets.only(bottom: media.bottom),
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.8,
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.faint,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.tr('pod.addFeed'),
                          style: types.sectionTitle.copyWith(color: palette.onSurface),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: TextField(
                    controller: controller,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: context.tr('pod.searchHint'),
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    ),
                    onSubmitted: (value) async {
                      if (value.trim().isEmpty) return;
                      setState(() => busy = true);
                      final found = await _searchPodcasts(value, services);
                      if (!context.mounted) return;
                      setState(() {
                        results = found;
                        busy = false;
                        searched = true;
                      });
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          onPressed: busy
                              ? null
                              : () async {
                                  setState(() => busy = true);
                                  final found =
                                      await _searchPodcasts(controller.text, services);
                                  if (!context.mounted) return;
                                  setState(() {
                                    results = found;
                                    busy = false;
                                    searched = true;
                                  });
                                },
                          icon: const Icon(Icons.search_rounded, size: 18),
                          label: Text(context.tr('pod.search')),
                        ),
                      ),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: busy
                              ? null
                              : () async {
                                  final url = controller.text.trim();
                                  if (!url.startsWith('http')) return;
                                  setState(() => busy = true);
                                  final show = await services.sync.addFeed(url);
                                  if (!context.mounted) return;
                                  Navigator.of(context).pop();
                                  if (show != null) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(context
                                            .tr('pod.added')
                                            .replaceAll('{name}', show.title)),
                                      ),
                                    );
                                  }
                                },
                          icon: const Icon(Icons.link_rounded, size: 18),
                          label: Text(context.tr('pod.feedUrl')),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                if (busy) const LinearProgressIndicator(minHeight: 2),
                Expanded(
                  child: results.isEmpty
                      ? EmptyState(
                          icon: Icons.podcasts_rounded,
                          title: searched
                              ? context.tr('search.noResults')
                              : context.tr('pod.search'),
                        )
                      : ListView.builder(
                          itemCount: results.length,
                          itemBuilder: (context, i) {
                            final r = results[i];
                            return ListTile(
                              leading: CoverArt(
                                url: r.imageUrl,
                                seed: r.title,
                                size: 48,
                                radius: Rad.thumb,
                              ),
                              title: Text(
                                r.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: types.body.copyWith(color: palette.onSurface),
                              ),
                              subtitle: Text(
                                r.author,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: types.caption.copyWith(color: palette.muted),
                              ),
                              trailing: const Icon(Icons.add_rounded),
                              onTap: () async {
                                setState(() => busy = true);
                                final show = await services.sync.addFeed(r.feedUrl);
                                if (!context.mounted) return;
                                Navigator.of(context).pop();
                                if (show != null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(context
                                          .tr('pod.added')
                                          .replaceAll('{name}', show.title)),
                                    ),
                                  );
                                }
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

typedef PodcastSearchResultLike = ({String title, String author, String feedUrl, String? imageUrl});

Future<List<PodcastSearchResultLike>> _searchPodcasts(
  String term,
  AppServices services,
) async {
  final found = await services.rss.search(term);
  return [
    for (final r in found)
      (
        title: r.title,
        author: r.author,
        feedUrl: r.feedUrl,
        imageUrl: r.imageUrl,
      ),
  ];
}

/// Import actions in one sheet.
Future<void> showImportSheet(BuildContext context) async {
  final services = AppScope.of(context);
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.palette.surface,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.audio_file_rounded),
            title: Text(context.tr('library.import')),
            onTap: () async {
              Navigator.of(context).pop();
              await _import(context, () => services.importer.pickFiles());
            },
          ),
          ListTile(
            leading: const Icon(Icons.folder_rounded),
            title: Text(context.tr('library.importFolder')),
            onTap: () async {
              Navigator.of(context).pop();
              await _import(context, () => services.importer.pickFolder());
            },
          ),
          ListTile(
            leading: const Icon(Icons.phone_android_rounded),
            title: Text(context.tr('search.files')),
            onTap: () async {
              Navigator.of(context).pop();
              await _import(context, () => services.importer.scanDevice());
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add_rounded),
            title: Text(context.tr('library.importM3U')),
            onTap: () async {
              Navigator.of(context).pop();
              await _import(context, () => services.importer.importPlaylistFile());
            },
          ),
          ListTile(
            leading: const Icon(Icons.link_rounded),
            title: Text(context.tr('link.add')),
            onTap: () {
              Navigator.of(context).pop();
              showAddLinkDialog(context);
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

Future<void> _import(
  BuildContext context,
  Future<ImportReport> Function() action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final label = context.tr('library.scanning');
  messenger.showSnackBar(SnackBar(content: Text(label)));
  final report = await action();
  messenger.hideCurrentSnackBar();
  if (report.added > 0) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(context.tr('library.scanned').replaceAll('{n}', '${report.added}')),
      ),
    );
  } else {
    messenger.showSnackBar(SnackBar(content: Text(context.tr('library.empty'))));
  }
}

/// Long-press menu for a track.
Future<void> showTrackMenu(BuildContext context, Track track) async {
  final services = AppScope.of(context);
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.palette.surface,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              children: [
                CoverArt(track: track, size: 48, radius: Rad.thumb),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.types.body.copyWith(
                          color: context.palette.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        track.artist.isEmpty
                            ? context.tr('common.unknownArtist')
                            : track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.types.caption
                            .copyWith(color: context.palette.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.playlist_play_rounded),
            title: Text(context.tr('player.playNext')),
            onTap: () async {
              Navigator.of(context).pop();
              await services.playback.playNext(track);
            },
          ),
          ListTile(
            leading: const Icon(Icons.queue_music_rounded),
            title: Text(context.tr('player.addToQueue')),
            onTap: () async {
              Navigator.of(context).pop();
              await services.playback.addToQueue(track);
            },
          ),
          ListTile(
            leading: Icon(
              track.favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            ),
            title: Text(
              track.favorite ? context.tr('player.unlike') : context.tr('player.like'),
            ),
            onTap: () async {
              Navigator.of(context).pop();
              await services.store.toggleFavorite(track.id);
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add_rounded),
            title: Text(context.tr('library.playlists')),
            onTap: () async {
              Navigator.of(context).pop();
              await _addToPlaylist(context, track);
            },
          ),
          if (track.isLink && track.cacheKey == null)
            ListTile(
              leading: const Icon(Icons.download_rounded),
              title: Text(context.tr('link.download')),
              onTap: () async {
                Navigator.of(context).pop();
                await services.downloader.downloadTrack(track);
              },
            ),
          if (track.cacheKey != null)
            ListTile(
              leading: const Icon(Icons.push_pin_rounded),
              title: Text(
                track.pinned ? context.tr('storage.unpin') : context.tr('storage.pin'),
              ),
              onTap: () async {
                Navigator.of(context).pop();
                await services.store.setPinned(track.id, !track.pinned);
                await services.cache.setPinned(track.cacheKey!, !track.pinned);
              },
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded),
            title: Text(context.tr('common.remove')),
            onTap: () async {
              Navigator.of(context).pop();
              await services.store.removeTrack(track.id);
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

Future<void> _addToPlaylist(BuildContext context, Track track) async {
  final services = AppScope.of(context);
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.palette.surface,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.add_rounded),
            title: Text(context.tr('library.playlists')),
            onTap: () async {
              final name = await showCreatePlaylistDialog(context);
              if (name == null) return;
              final pl = await services.store.createPlaylist(name, [track.id]);
              if (context.mounted) Navigator.of(context).pop(pl.id);
            },
          ),
          for (final pl in services.store.playlists)
            ListTile(
              title: Text(pl.name),
              onTap: () async {
                await services.store.addToPlaylist(pl.id, [track.id]);
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
        ],
      ),
    ),
  );
}

Future<String?> showCreatePlaylistDialog(BuildContext context) async {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.tr('library.playlists')),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'Name'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('common.cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(controller.text.trim()),
          child: Text(context.tr('common.save')),
        ),
      ],
    ),
  );
}

