import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/models.dart';
import '../../playback/playback_controller.dart';
import '../app.dart';
import '../widgets/cover_art.dart';
import '../widgets/media_card.dart';

/// The queue: what is playing now, then what comes after, reorderable.
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(
        title: Text(context.tr('player.queue')),
        actions: [
          IconButton(
            tooltip: context.tr('player.clearQueue'),
            onPressed: services.playback.clearQueue,
            icon: const Icon(Icons.playlist_remove_rounded),
          ),
        ],
      ),
      body: QueueList(playback: services.playback),
    );
  }
}

class QueueList extends StatelessWidget {
  final PlaybackController playback;
  final bool compact;
  const QueueList({super.key, required this.playback, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    final services = AppScope.of(context);

    return ListenableBuilder(
      listenable: playback,
      builder: (context, _) {
        final queue = playback.queue;
        final current = playback.current;
        final index = playback.currentIndex;
        if (queue.isEmpty) {
          return EmptyState(
            icon: Icons.queue_music_rounded,
            title: context.tr('player.upNext'),
            body: context.tr('home.empty.body'),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(compact ? 20 : 16, 8, 16, 8),
              child: Text(
                context.tr('player.upNext'),
                style: types.sectionTitle.copyWith(color: palette.onSurface),
              ),
            ),
            Expanded(
              child: ReorderableListView.builder(
                padding: EdgeInsets.only(bottom: compact ? 24 : 96),
                itemCount: queue.length,
                onReorder: (from, to) {
                  if (to > from) to -= 1;
                  playback.moveInQueue(from, to);
                },
                buildDefaultDragHandles: !compact,
                itemBuilder: (context, i) {
                  final track = queue[i];
                  final isCurrent = current?.id == track.id && i == index;
                  return Padding(
                    key: ValueKey('${track.id}_$i'),
                    padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16),
                    child: TrackRow(
                      track: track,
                      selected: isCurrent,
                      trailing: compact
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () => playback.removeFromQueue(i),
                            ),
                      onTap: () => playback.playAt(i),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
