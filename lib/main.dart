import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'data/cache/cache_manager.dart';
import 'data/cache/downloader.dart';
import 'data/library/link_importer.dart';
import 'data/library/local_importer.dart';
import 'data/lyrics/lyrics.dart';
import 'data/notifications/podcast_notifier.dart';
import 'data/podcasts/rss_service.dart';
import 'data/store/app_store.dart';
import 'data/update/update_service.dart';
import 'core/theme/palette_source.dart';
import 'playback/audio_handler.dart';
import 'playback/playback_controller.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final dir = await getApplicationSupportDirectory();
  final store = AppStore(dir);
  await store.load();

  final cache = CacheManager(store);
  final downloader = Downloader(store: store, cache: cache);
  final importer = LocalImporter(store);
  final links = LinkImporter(store);
  final rss = RssService();
  final notifier = PodcastNotifier();
  await notifier.init();
  final sync = PodcastSync(store: store, rss: rss, notifier: notifier);
  final lyrics = LrclibClient();
  final updates = UpdateService();
  final paletteSource = PaletteSource();

  final playback = PlaybackController(store: store, cache: cache);
  await playback.init();

  late final AudioHandler audioHandler;
  if (Platform.isAndroid) {
    audioHandler = await AudioService.init(
      builder: () => MusicAudioHandler(controller: playback, store: store),
      config: audioServiceConfig,
    );
  } else {
    audioHandler = MusicAudioHandler(controller: playback, store: store);
  }

  final services = AppServices(
    store: store,
    cache: cache,
    downloader: downloader,
    importer: importer,
    links: links,
    rss: rss,
    sync: sync,
    notifier: notifier,
    lyrics: lyrics,
    updates: updates,
    paletteSource: paletteSource,
    playback: playback,
    audioHandler: audioHandler,
  );

  runApp(MusicApp(services: services));

  // Background work that should not hold up the first frame.
  unawaited(cache.syncWithDisk());
  sync.start();
  unawaited(playback.restoreResume());
  unawaited(_startupRefresh(store, sync, updates));
}

Future<void> _startupRefresh(
  AppStore store,
  PodcastSync sync,
  UpdateService updates,
) async {
  final last = store.shows
      .map((s) => s.lastCheckedAt)
      .whereType<DateTime>()
      .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
  final due = last == null ||
      DateTime.now().difference(last) > PodcastSync.refreshInterval;
  if (due && store.shows.isNotEmpty) {
    await sync.refreshAll();
  }
  if (store.settings.updateRepo.isNotEmpty) {
    final info = await updates.check(store.settings.updateRepo);
    final current = await updates.currentVersion();
    if (info != null && updates.isNewer(info.version, current)) {
      store.setPendingUpdate(info.version);
    }
  }
}
