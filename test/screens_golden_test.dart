import 'dart:io';

import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:music_app/core/i18n/l10n.dart';
import 'package:music_app/core/theme/app_theme.dart';
import 'package:music_app/core/theme/palette.dart';
import 'package:music_app/data/cache/cache_manager.dart';
import 'package:music_app/data/cache/downloader.dart';
import 'package:music_app/data/library/link_importer.dart';
import 'package:music_app/data/library/local_importer.dart';
import 'package:music_app/data/lyrics/lyrics.dart';
import 'package:music_app/data/models/models.dart';
import 'package:music_app/data/notifications/podcast_notifier.dart';
import 'package:music_app/data/podcasts/rss_service.dart';
import 'package:music_app/data/store/app_store.dart';
import 'package:music_app/data/update/update_service.dart';
import 'package:music_app/core/theme/palette_source.dart';
import 'package:music_app/playback/playback_controller.dart';
import 'package:audio_service/audio_service.dart';
import 'package:music_app/ui/app.dart';
import 'package:music_app/ui/shell/root_shell.dart';
import 'package:music_app/ui/library/library_screen.dart';
import 'package:music_app/ui/player/now_playing_screen.dart';
import 'package:music_app/ui/player/queue_screen.dart';
import 'package:music_app/ui/podcasts/podcasts_screen.dart';
import 'package:music_app/ui/search/search_screen.dart';
import 'package:music_app/ui/settings/settings_screen.dart';

/// Renders the real screens with real fonts and seeded data, and writes the
/// images into test/goldens so the layout can be inspected without a device.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late AppServices services;
  late AppStore store;

  Future<void> loadFonts() async {
    final loader = FontLoader('PlexArabic');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'));
    }
    await loader.load();

    // The icon font lives in the Flutter SDK, not in the app bundle.
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
        '${Platform.environment['HOME']}/sdk/flutter';
    final iconFile = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (iconFile.existsSync()) {
      final bytes = await iconFile.readAsBytes();
      final iconLoader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await iconLoader.load();
    }
  }

  setUpAll(() async {
    await loadFonts();
    temp = await Directory.systemTemp.createTemp('music_ui');
    store = AppStore(temp);
    await store.load();
    await _seed(store);

    final cache = CacheManager(store);
    final playback = PlaybackController(store: store, cache: cache);
    services = AppServices(
      store: store,
      cache: cache,
      downloader: Downloader(store: store, cache: cache),
      importer: LocalImporter(store),
      links: LinkImporter(store),
      rss: RssService(),
      sync: PodcastSync(store: store, rss: RssService(), notifier: PodcastNotifier()),
      notifier: PodcastNotifier(),
      lyrics: LrclibClient(),
      updates: UpdateService(),
      paletteSource: PaletteSource(),
      playback: playback,
      audioHandler: BaseAudioHandler(),
    );
    services.playback.debugSetCurrent(store.tracks.first,
        position: const Duration(minutes: 1, seconds: 42));
  });

  tearDownAll(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  Widget host(Widget child, {Locale locale = const Locale('en')}) {
    final l10n = L10n(locale.languageCode == 'ar' ? AppLanguage.ar : AppLanguage.en);
    return L10nScope(
      l10n: l10n,
      child: AppScope(
        services: services,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: locale,
          theme: AppTheme.of(AppPalette.fallback, arabic: l10n.isArabic),
          home: Scaffold(body: child),
        ),
      ),
    );
  }

  Future<void> shoot(
    WidgetTester tester,
    Widget child,
    String name, {
    Size size = const Size(411, 914),
    double dpr = 2,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = Size(size.width * dpr, size.height * dpr);
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(child, locale: locale));
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  testWidgets('home', (tester) async {
    await shoot(tester, const RootShell(), 'home_phone');
  });

  testWidgets('home arabic', (tester) async {
    await shoot(tester, const RootShell(), 'home_phone_ar',
        locale: const Locale('ar'));
  });

  testWidgets('library', (tester) async {
    await shoot(tester, const LibraryScreen(), 'library_phone');
  });

  testWidgets('search', (tester) async {
    await shoot(tester, const SearchScreen(), 'search_phone');
  });

  testWidgets('now playing', (tester) async {
    await shoot(tester, const NowPlayingScreen(), 'now_playing_phone');
  });

  testWidgets('queue', (tester) async {
    await shoot(tester, const QueueScreen(), 'queue_phone');
  });

  testWidgets('settings', (tester) async {
    await shoot(tester, const SettingsScreen(), 'settings_phone');
  });

  testWidgets('podcast show', (tester) async {
    final show = store.shows.first;
    await shoot(tester, ShowScreen(showId: show.id), 'podcast_show_phone');
  });

  testWidgets('desktop home', (tester) async {
    await shoot(tester, const RootShell(), 'home_desktop',
        size: const Size(1400, 900), dpr: 1);
  });
}

Future<void> _seed(AppStore store) async {
  final now = DateTime.now();
  final albums = <String, List<String>>{
    'تملي معاك': ['تملي معاك', 'لو حق روحي معاك', 'وأنا ماليش غيرك'],
    'نور العين': ['نور العين', 'بحبك', 'تيجي نتصور'],
    'ليفات عربية': ['ليلة', 'مزاج', 'شكرًا'],
  };
  var i = 0;
  for (final entry in albums.entries) {
    for (final title in entry.value) {
      i++;
      await store.upsertTrack(Track(
        id: 'tr_$i',
        title: title,
        artist: i <= 3 ? 'عمرو دياب' : (i <= 6 ? 'محمد حماقي' : 'رامي صبري'),
        album: entry.key,
        albumId: 'al_${entry.key}',
        uri: '/music/$i.mp3',
        durationMs: 180000 + i * 20000,
        addedAt: now.subtract(Duration(days: i)),
        lastPlayedAt: now.subtract(Duration(hours: i)),
        playCount: 12 - i,
        favorite: i % 4 == 0,
      ));
    }
  }
  await store.createPlaylist('مزاج هادي', ['tr_1', 'tr_4', 'tr_7']);
  await store.createPlaylist('جيم', ['tr_2', 'tr_5']);

  final show = Show(
    id: 'sh_1',
    title: 'سوالف برّس',
    author: 'Podcast Network',
    description:
        'حلقات أسبوعية عن الحياة والسينما والموسيقى، مع ضيوف من كل مكان.',
    feedUrl: 'https://example.com/feed.xml',
    addedAt: now,
    autoDownload: true,
  );
  await store.upsertShow(show);
  await store.upsertShow(Show(
    id: 'sh_2',
    title: 'فنجان',
    author: 'Fenjan',
    feedUrl: 'https://example.com/fenjan.xml',
    addedAt: now,
  ));
  for (var e = 1; e <= 6; e++) {
    await store.upsertEpisode(Episode(
      id: 'ep_$e',
      showId: show.id,
      title: 'الحلقة $e: الكلام اللي بنخاف نقوله',
      description: 'وصف الحلقة',
      audioUrl: 'https://example.com/ep$e.mp3',
      publishedAt: now.subtract(Duration(days: e * 3)),
      durationMs: 2400000 + e * 60000,
      positionMs: e == 2 ? 600000 : 0,
      played: e > 4,
      isNew: e == 1,
    ));
  }
}
