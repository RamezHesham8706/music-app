import 'dart:async';
import 'dart:typed_data';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations;
import 'package:material_ui/material_ui.dart';

import '../core/i18n/l10n.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/palette.dart';
import '../core/theme/palette_source.dart';
import '../data/cache/cache_manager.dart';
import '../data/cache/downloader.dart';
import '../data/library/link_importer.dart';
import '../data/library/local_importer.dart';
import '../data/lyrics/lyrics.dart';
import '../data/models/models.dart';
import '../data/notifications/podcast_notifier.dart';
import '../data/podcasts/rss_service.dart';
import '../data/store/app_store.dart';
import '../data/update/update_service.dart';
import '../playback/playback_controller.dart';
import 'shell/root_shell.dart';

/// Every long-lived service the UI needs, in one place.
class AppServices {
  final AppStore store;
  final CacheManager cache;
  final Downloader downloader;
  final LocalImporter importer;
  final LinkImporter links;
  final RssService rss;
  final PodcastSync sync;
  final PodcastNotifier notifier;
  final LrclibClient lyrics;
  final UpdateService updates;
  final PaletteSource paletteSource;
  final PlaybackController playback;
  final AudioHandler audioHandler;

  const AppServices({
    required this.store,
    required this.cache,
    required this.downloader,
    required this.importer,
    required this.links,
    required this.rss,
    required this.sync,
    required this.notifier,
    required this.lyrics,
    required this.updates,
    required this.paletteSource,
    required this.playback,
    required this.audioHandler,
  });
}

class AppScope extends InheritedWidget {
  final AppServices services;
  const AppScope({super.key, required this.services, required super.child});

  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => oldWidget.services != services;
}

class MusicApp extends StatefulWidget {
  final AppServices services;
  const MusicApp({super.key, required this.services});

  @override
  State<MusicApp> createState() => _MusicAppState();
}

class _MusicAppState extends State<MusicApp> with SingleTickerProviderStateMixin {
  late final AnimationController _paletteAnim;
  AppPalette _from = AppPalette.fallback;
  AppPalette _to = AppPalette.fallback;
  String? _paletteKey;
  String? _lastTrackId;
  AppLanguage _language = AppLanguage.en;

  AppServices get services => widget.services;

  @override
  void initState() {
    super.initState();
    _paletteAnim = AnimationController(
      vsync: this,
      duration: Tok_paletteWindow,
      value: 1,
    );
    _language = services.store.settings.language == 'ar'
        ? AppLanguage.ar
        : AppLanguage.en;
    services.store.addListener(_onStoreChanged);
    services.playback.addListener(_onPlaybackChanged);
    _refreshPalette(force: true);
  }

  @override
  void dispose() {
    services.store.removeListener(_onStoreChanged);
    services.playback.removeListener(_onPlaybackChanged);
    _paletteAnim.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    final next = services.store.settings.language == 'ar'
        ? AppLanguage.ar
        : AppLanguage.en;
    if (next != _language) {
      setState(() => _language = next);
    }
    if (!services.store.settings.followCoverPalette) {
      _setPalette(AppPalette.fallback, key: 'fixed');
    }
  }

  void _onPlaybackChanged() {
    final id = services.playback.current?.id;
    if (id != _lastTrackId) {
      _lastTrackId = id;
      _refreshPalette();
    }
  }

  Future<void> _refreshPalette({bool force = false}) async {
    if (!services.store.settings.followCoverPalette) {
      _setPalette(AppPalette.fallback, key: 'fixed');
      return;
    }
    final track = services.playback.current;
    final key = services.paletteSource.keyFor(track) ?? 'fallback';
    if (!force && key == _paletteKey) return;
    _paletteKey = key;
    Uint8List? bytes;
    if (track != null) bytes = await services.paletteSource.bytesFor(track);
    final palette = bytes == null
        ? AppPalette.fallback
        : await PaletteEngine.fromImageBytes(bytes);
    if (!mounted) return;
    _setPalette(palette, key: key);
  }

  void _setPalette(AppPalette palette, {required String key}) {
    if (palette == _to) return;
    setState(() {
      _from = _currentPalette;
      _to = palette;
      _paletteKey = key;
    });
    _paletteAnim.forward(from: 0);
  }

  AppPalette get _currentPalette {
    final t = _paletteAnim.value;
    if (t >= 1) return _to;
    return AppPalette.lerpStaggered(_from, _to, t);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n(_language);
    return L10nScope(
      l10n: l10n,
      child: AnimatedBuilder(
        animation: _paletteAnim,
        builder: (context, _) {
          final palette = _currentPalette;
          return AppScope(
            services: services,
            child: MaterialApp(
              title: 'Music',
              debugShowCheckedModeBanner: false,
              locale: l10n.locale,
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: AppTheme.of(palette, arabic: l10n.isArabic),
              home: const RootShell(),
            ),
          );
        },
      ),
    );
  }
}

/// 600ms of palette crossfade plus the 80ms text stagger.
const Duration Tok_paletteWindow = Duration(milliseconds: 680);
