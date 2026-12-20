import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../app.dart';
import '../widgets/cover_art.dart';

/// Cache and downloads, biggest files first, with pinning.
class StorageScreen extends StatelessWidget {
  const StorageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final store = services.store;
    final palette = context.palette;
    final types = context.types;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final entries = store.cacheEntries.toList()
          ..sort((a, b) => b.bytes.compareTo(a.bytes));
        final limit = store.settings.cacheLimitBytes;
        return Scaffold(
          backgroundColor: palette.background,
          appBar: AppBar(title: Text(context.tr('storage.title'))),
          body: ListView(
            padding: EdgeInsets.fromLTRB(context.layout.edge, 8, context.layout.edge, 40),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fmtBytes(store.cacheBytes),
                          style: types.display.copyWith(color: palette.onSurface),
                        ),
                        Text(
                          limit == 0
                              ? context.tr('settings.unlimited')
                              : '${context.tr('settings.cacheLimit')}: ${fmtBytes(limit)}',
                          style: types.caption.copyWith(color: palette.muted),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: () async {
                      await services.cache.clearAll();
                    },
                    child: Text(context.tr('settings.clearCache')),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: limit == 0
                      ? 0
                      : (store.cacheBytes / limit).clamp(0.0, 1.0),
                  minHeight: 4,
                  backgroundColor: palette.onSurface.withValues(alpha: 0.12),
                  valueColor: AlwaysStoppedAnimation(palette.accent),
                ),
              ),
              const SizedBox(height: 24),
              SectionHeader(title: context.tr('storage.largest')),
              if (entries.isEmpty)
                Text(
                  context.tr('library.empty'),
                  style: types.body.copyWith(color: palette.muted),
                ),
              for (final entry in entries.take(20))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CoverArt(seed: entry.key, size: 44, radius: Rad.thumb),
                  title: Text(
                    entry.title.isEmpty ? entry.key : entry.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: types.body.copyWith(color: palette.onSurface),
                  ),
                  subtitle: Text(
                    '${fmtBytes(entry.bytes)} · ${fmtRelativeDate(entry.lastUsedAt)}',
                    style: types.caption.copyWith(color: palette.muted),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: entry.pinned
                            ? context.tr('storage.unpin')
                            : context.tr('storage.pin'),
                        onPressed: () => services.cache.setPinned(entry.key, !entry.pinned),
                        icon: Icon(
                          entry.pinned
                              ? Icons.push_pin_rounded
                              : Icons.push_pin_outlined,
                          size: 18,
                          color: entry.pinned ? palette.accent : palette.muted,
                        ),
                      ),
                      IconButton(
                        tooltip: context.tr('storage.delete'),
                        onPressed: () => services.cache.deleteKey(entry.key),
                        icon: Icon(Icons.delete_outline_rounded,
                            size: 18, color: palette.muted),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
