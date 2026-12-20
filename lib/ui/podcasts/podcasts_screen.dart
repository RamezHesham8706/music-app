import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../../data/models/models.dart';
import '../app.dart';
import '../widgets/cover_art.dart';
import '../widgets/dialogs.dart';
import '../widgets/media_card.dart';

/// All followed shows.
class PodcastsScreen extends StatelessWidget {
  const PodcastsScreen({super.key});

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
        final shows = store.shows;
        return Scaffold(
          backgroundColor: palette.background,
          appBar: AppBar(
            title: Text(context.tr('library.podcasts')),
            actions: [
              IconButton(
                tooltip: context.tr('pod.refresh'),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  messenger.showSnackBar(
                    SnackBar(content: Text(context.tr('pod.refreshing'))),
                  );
                  final count = await services.sync.refreshAll();
                  messenger.hideCurrentSnackBar();
                  if (count > 0) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          context.tr('pod.latest') + ': $count',
                        ),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.refresh_rounded),
              ),
              IconButton(
                onPressed: () => showAddPodcastDialog(context),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          body: shows.isEmpty
              ? EmptyState(
                  icon: Icons.podcasts_rounded,
                  title: context.tr('pod.empty'),
                  body: context.tr('pod.emptyBody'),
                  action: FilledButton(
                    onPressed: () => showAddPodcastDialog(context),
                    child: Text(context.tr('pod.addFeed')),
                  ),
                )
              : ListView.builder(
                  padding: EdgeInsets.fromLTRB(layout.edge, 8, layout.edge, 32),
                  itemCount: shows.length,
                  itemBuilder: (context, i) {
                    final show = shows[i];
                    final episodes = store.episodesOf(show.id);
                    final latest = episodes.isEmpty ? null : episodes.first;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(Rad.panel),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => ShowScreen(showId: show.id)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              CoverArt(
                                url: show.imageUrl,
                                seed: show.id,
                                size: 64,
                                radius: Rad.album,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      show.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: types.cardTitle
                                          .copyWith(color: palette.onSurface),
                                    ),
                                    if (latest != null)
                                      Text(
                                        latest.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: types.caption
                                            .copyWith(color: palette.muted),
                                      ),
                                    Text(
                                      context.tr('common.episodes').replaceAll(
                                            '{n}',
                                            '${episodes.length}',
                                          ),
                                      style: types.caption.copyWith(color: palette.faint),
                                    ),
                                  ],
                                ),
                              ),
                              if (latest != null)
                                IconButton(
                                  onPressed: () async {
                                    final track = episodeToTrack(latest, show);
                                    await services.playback.playTrack(track);
                                  },
                                  icon: Icon(Icons.play_circle_fill_rounded,
                                      color: palette.accent, size: 32),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

Track episodeToTrack(Episode episode, Show show) {
  return Track(
    id: 'ep:${episode.id}',
    title: episode.title,
    artist: show.title,
    album: show.title,
    uri: episode.filePath ?? episode.audioUrl,
    source: TrackSource.podcast,
    durationMs: episode.durationMs,
    artUrl: show.imageUrl,
    addedAt: episode.publishedAt ?? DateTime.now(),
    showId: show.id,
    episodeId: episode.id,
  );
}

/// A single show: cover, description, follow and auto-download switches, and
/// the episode list with progress.
class ShowScreen extends StatelessWidget {
  final String showId;
  const ShowScreen({super.key, required this.showId});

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
        final show = store.show(showId);
        if (show == null) {
          return Scaffold(
            backgroundColor: palette.background,
            appBar: AppBar(),
            body: EmptyState(
              icon: Icons.podcasts_rounded,
              title: context.tr('pod.empty'),
            ),
          );
        }
        final episodes = store.episodesOf(show.id);
        return Scaffold(
          backgroundColor: palette.background,
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                backgroundColor: palette.background,
                expandedHeight: 220,
                flexibleSpace: FlexibleSpaceBar(
                  background: Padding(
                    padding: EdgeInsets.fromLTRB(layout.edge, 56, layout.edge, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        CoverArt(
                          url: show.imageUrl,
                          seed: show.id,
                          size: 140,
                          radius: Rad.album,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                show.title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: types.screenTitle.copyWith(color: palette.onSurface),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                show.author,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: types.caption.copyWith(color: palette.muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  IconButton(
                    tooltip: context.tr('pod.refresh'),
                    onPressed: () => services.sync.refreshShow(show),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                  IconButton(
                    tooltip: context.tr('pod.unsubscribe'),
                    onPressed: () async {
                      await store.removeShow(show.id);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                ],
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: layout.edge),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (show.description.isNotEmpty) ...[
                        Text(
                          show.description,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: types.body.copyWith(color: palette.muted),
                        ),
                        const SizedBox(height: 12),
                      ],
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: show.autoDownload,
                        onChanged: (value) async {
                          await store.upsertShow(show.copyWith(autoDownload: value));
                        },
                        title: Text(
                          context.tr('pod.autoDownload'),
                          style: types.body.copyWith(color: palette.onSurface),
                        ),
                        activeThumbColor: palette.accent,
                      ),
                      Divider(color: palette.hairline),
                      SectionHeader(title: context.tr('pod.episodes')),
                    ],
                  ),
                ),
              ),
              if (episodes.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.podcasts_rounded,
                    title: context.tr('pod.noEpisodes'),
                  ),
                )
              else
                SliverList.builder(
                  itemCount: episodes.length,
                  itemBuilder: (context, i) {
                    final episode = episodes[i];
                    return _EpisodeRow(show: show, episode: episode);
                  },
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        );
      },
    );
  }
}

class _EpisodeRow extends StatelessWidget {
  final Show show;
  final Episode episode;
  const _EpisodeRow({required this.show, required this.episode});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final palette = context.palette;
    final types = context.types;
    final date = episode.publishedAt == null
        ? ''
        : fmtRelativeDate(episode.publishedAt!);
    final duration = episode.durationMs > 0 ? fmtMillis(episode.durationMs) : '';

    return InkWell(
      onTap: () async {
        final track = episodeToTrack(episode, show);
        await services.playback.playTrack(track);
        await services.store.updateEpisode(episode.copyWith(isNew: false));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (episode.isNew)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: palette.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                Expanded(
                  child: Text(
                    episode.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: types.body.copyWith(
                      color: palette.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  [date, duration].where((e) => e.isNotEmpty).join(' · '),
                  style: types.caption.copyWith(color: palette.faint),
                ),
                const Spacer(),
                if (episode.played)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(Icons.check_circle_rounded,
                        size: 14, color: palette.faint),
                  ),
                if (episode.downloaded)
                  IconButton(
                    tooltip: context.tr('pod.downloaded'),
                    onPressed: () => services.cache.deleteEpisodeFile(episode),
                    icon: Icon(Icons.offline_pin_rounded,
                        size: 18, color: palette.accent),
                  )
                else
                  IconButton(
                    tooltip: context.tr('pod.download'),
                    onPressed: () => services.downloader.downloadEpisode(episode),
                    icon: Icon(Icons.download_rounded, size: 18, color: palette.muted),
                  ),
              ],
            ),
            if (episode.progress > 0 && !episode.played)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: episode.progress,
                    minHeight: 2,
                    backgroundColor: palette.onSurface.withValues(alpha: 0.12),
                    valueColor: AlwaysStoppedAnimation(palette.accent),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
