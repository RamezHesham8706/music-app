import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/models.dart';
import '../app.dart';
import '../player/now_playing_screen.dart';
import '../widgets/cover_art.dart';
import '../widgets/dialogs.dart';
import '../widgets/media_card.dart';
import '../podcasts/podcasts_screen.dart';

/// One search box over everything local, with chips for the source.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';
  String _source = 'all';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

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
        final tracks = _query.isEmpty ? <Track>[] : store.searchTracks(_query);
        final shows = _query.isEmpty ? <Show>[] : store.searchShows(_query);
        final filteredTracks = tracks.where((t) {
          return switch (_source) {
            'files' => t.isLocal,
            'links' => t.isLink,
            'podcasts' => t.isPodcast,
            'music' => !t.isPodcast,
            _ => true,
          };
        }).toList();
        final filteredShows = _source == 'all' || _source == 'podcasts' ? shows : <Show>[];

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(layout.edge, 16, layout.edge, 0),
              sliver: SliverToBoxAdapter(
                child: Text(
                  context.tr('nav.search'),
                  style: types.display.copyWith(color: palette.onSurface),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(layout.edge, 16, layout.edge, 0),
              sliver: SliverToBoxAdapter(
                child: TextField(
                  controller: _controller,
                  onChanged: (value) => setState(() => _query = value),
                  style: types.body.copyWith(color: palette.onSurface),
                  decoration: InputDecoration(
                    hintText: context.tr('search.hint'),
                    prefixIcon: const Icon(Icons.search_rounded, size: 22),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _controller.clear();
                              setState(() => _query = '');
                            },
                          ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(layout.edge, 12, 0, 0),
              sliver: SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final entry in [
                        ('all', context.tr('search.all')),
                        ('podcasts', context.tr('search.podcasts')),
                        ('music', context.tr('search.music')),
                        ('files', context.tr('search.files')),
                        ('links', context.tr('search.links')),
                      ]) ...[
                        AppChip(
                          label: entry.$2,
                          selected: _source == entry.$1,
                          onTap: () => setState(() => _source = entry.$1),
                        ),
                        const SizedBox(width: 8),
                      ],
                      SizedBox(width: layout.edge),
                    ],
                  ),
                ),
              ),
            ),
            if (_query.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.search_rounded,
                  title: context.tr('search.hint'),
                  body: context.tr('search.noResultsBody'),
                ),
              )
            else if (filteredTracks.isEmpty && filteredShows.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.search_off_rounded,
                  title: context.tr('search.noResults'),
                  body: context.tr('search.noResultsBody'),
                ),
              )
            else ...[
              if (filteredShows.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(layout.edge, layout.sectionGap, layout.edge, 0),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      SectionHeader(title: context.tr('search.podcasts')),
                      for (final show in filteredShows)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CoverArt(
                            url: show.imageUrl,
                            seed: show.id,
                            size: 48,
                            radius: Rad.thumb,
                          ),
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
                        ),
                    ]),
                  ),
                ),
              if (filteredTracks.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(layout.edge, layout.sectionGap, layout.edge, 32),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      SectionHeader(
                        title: _source == 'podcasts'
                            ? context.tr('search.podcasts')
                            : context.tr('search.music'),
                      ),
                      for (final track in filteredTracks)
                        TrackRow(
                          track: track,
                          onTap: () async {
                            await services.playback.playTrack(track, queue: filteredTracks);
                            if (context.mounted) openNowPlaying(context);
                          },
                          onLongPress: () => showTrackMenu(context, track),
                        ),
                    ]),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}
