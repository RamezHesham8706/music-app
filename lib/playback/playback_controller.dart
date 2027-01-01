import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../data/cache/cache_manager.dart';
import '../data/models/models.dart';
import '../data/store/app_store.dart';
import '../core/utils/format.dart';

/// Everything that decides what plays and how.
///
/// The queue lives inside just_audio as a sequence of sources, so moving to the
/// next track is gapless and the player keeps working while the UI is gone.
/// This class owns that player, the audio effects, the sleep timer and the
/// caching of streamed links.
class PlaybackController extends ChangeNotifier {
  final AppStore store;
  final CacheManager cache;

  late final AudioPlayer player;
  AndroidEqualizer? _equalizer;
  AndroidLoudnessEnhancer? _boost;

  final List<StreamSubscription<dynamic>> _subs = [];

  Track? _current;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffered = Duration.zero;
  bool _playing = false;
  ProcessingState _processing = ProcessingState.idle;
  String? _error;
  bool _shuffle = false;
  TrackRepeat _repeat = TrackRepeat.off;
  double _speed = 1.0;
  double _cacheProgress = 0;
  Timer? _sleepTimer;
  Timer? _positionSaver;
  DateTime? _sleepEndsAt;
  int _sleepRemainingSeconds = 0;
  bool _disposed = false;

  PlaybackController({required this.store, required this.cache}) {
    final effects = <AndroidAudioEffect>[];
    if (Platform.isAndroid) {
      _equalizer = AndroidEqualizer();
      _boost = AndroidLoudnessEnhancer();
      effects.addAll([_equalizer!, _boost!]);
    }
    player = AudioPlayer(
      audioPipeline: AudioPipeline(androidAudioEffects: effects),
      handleInterruptions: true,
    );
    _wire();
  }

  // ------------------------------------------------------------------ state

  Track? get current => _current;
  bool get playing => _playing;
  Duration get position => _position;
  Duration get duration => _duration;
  Duration get buffered => _buffered;
  ProcessingState get processing => _processing;
  bool get isLoading => _processing == ProcessingState.loading ||
      _processing == ProcessingState.buffering;
  String? get error => _error;
  bool get shuffle => _shuffle;
  TrackRepeat get repeat => _repeat;
  double get speed => _speed;
  double get cacheProgress => _cacheProgress;
  int get sleepRemainingSeconds => _sleepRemainingSeconds;

  bool get hasTrack => _current != null;

  List<Track> get queue {
    final seq = player.sequenceState?.sequence;
    if (seq == null) return const [];
    return seq.map((s) => s.tag).whereType<Track>().toList(growable: false);
  }

  int get currentIndex => player.currentIndex ?? 0;

  Future<void> init() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    _speed = store.settings.defaultSpeed;
    await player.setSpeed(_speed);
    await _applyEffects();
    await store.cacheDir.create(recursive: true);
  }

  void _wire() {
    _subs.add(player.playerStateStream.listen((state) {
      _playing = state.playing;
      _processing = state.processingState;
      _notify();
      if (state.processingState == ProcessingState.completed) {
        _onCompleted();
      }
    }));
    _subs.add(player.positionStream.listen((value) {
      _position = value;
      _notify();
    }));
    _subs.add(player.durationStream.listen((value) {
      _duration = value ?? Duration.zero;
      _notify();
    }));
    _subs.add(player.bufferedPositionStream.listen((value) {
      _buffered = value;
      _notify();
    }));
    _subs.add(player.currentIndexStream.listen((index) {
      _syncCurrentFromSequence();
      _notify();
    }));
    _subs.add(player.sequenceStateStream.listen((_) => _notify()));
    _subs.add(player.playbackEventStream.listen(
      (_) {},
      onError: (Object e, StackTrace st) {
        _error = 'Playback error';
        _notify();
      },
    ));
    _positionSaver = Timer.periodic(const Duration(seconds: 5), (_) => _savePosition());
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  void _syncCurrentFromSequence() {
    final seq = player.sequenceState?.sequence;
    final index = player.currentIndex;
    if (seq == null || index == null || index < 0 || index >= seq.length) {
      return;
    }
    final tag = seq[index].tag;
    if (tag is Track && tag.id != _current?.id) {
      _current = tag;
      _error = null;
      _cacheProgress = 0;
      _applyTrackGain(tag);
      _watchCacheProgress(tag);
    }
  }

  // -------------------------------------------------------------- playing

  /// Builds the queue and starts at [startIndex].
  Future<void> playQueue(
    List<Track> tracks, {
    int startIndex = 0,
    bool shuffle = false,
  }) async {
    if (tracks.isEmpty) return;
    final sources = <AudioSource>[];
    for (final track in tracks) {
      sources.add(await _sourceFor(track));
    }
    _shuffle = shuffle;
    player.setShuffleModeEnabled(shuffle);
    try {
      await player.setAudioSources(
        sources,
        initialIndex: startIndex.clamp(0, tracks.length - 1),
        initialPosition: Duration.zero,
        preload: true,
      );
      _current = tracks[startIndex.clamp(0, tracks.length - 1)];
      _syncCurrentFromSequence();
      await player.play();
      await store.recordPlay(_current!.id);
      _startEpisodeTracking();
    } catch (e) {
      _error = 'Could not play this track';
      _notify();
    }
  }

  Future<void> playTrack(Track track, {List<Track>? queue}) async {
    final list = queue ?? [track];
    final index = list.indexWhere((t) => t.id == track.id);
    await playQueue(list, startIndex: index < 0 ? 0 : index);
  }

  Future<void> toggle() async {
    if (_current == null) return;
    if (_playing) {
      await player.pause();
      await _savePosition();
    } else {
      if (_processing == ProcessingState.completed) {
        await player.seek(Duration.zero, index: currentIndex);
      }
      await player.play();
    }
  }

  Future<void> pause() async {
    await player.pause();
    await _savePosition();
  }

  /// Jumps to a position in the queue and plays it.
  Future<void> playAt(int index) async {
    if (player.sequenceState == null) return;
    if (index < 0 || index >= player.sequenceState!.sequence.length) return;
    await player.seek(Duration.zero, index: index);
    await player.play();
    final track = _current;
    if (track != null) await store.recordPlay(track.id);
  }

  Future<void> next() async {
    if (player.hasNext) {
      await player.seekToNext();
      final track = _current;
      if (track != null) await store.recordPlay(track.id);
      _startEpisodeTracking();
    } else if (_repeat == TrackRepeat.all && queue.isNotEmpty) {
      await player.seek(Duration.zero, index: 0);
      await player.play();
    }
  }

  Future<void> previous() async {
    if (_position.inSeconds > 3 || !player.hasPrevious) {
      await seek(Duration.zero);
      return;
    }
    await player.seekToPrevious();
  }

  Future<void> seek(Duration position) async {
    final clamped = position < Duration.zero ? Duration.zero : position;
    await player.seek(clamped);
    await _savePosition();
  }

  Future<void> seekBy(int seconds) async {
    final target = _position + Duration(seconds: seconds);
    await seek(target < Duration.zero ? Duration.zero : target);
  }

  Future<void> setShuffle(bool value) async {
    _shuffle = value;
    player.setShuffleModeEnabled(value);
    _notify();
  }

  Future<void> setRepeat(TrackRepeat mode) async {
    _repeat = mode;
    player.setLoopMode(switch (mode) {
      TrackRepeat.off => LoopMode.off,
      TrackRepeat.all => LoopMode.all,
      TrackRepeat.one => LoopMode.one,
    });
    _notify();
  }

  Future<void> setSpeed(double value) async {
    _speed = value;
    await player.setSpeed(value);
    _notify();
  }

  Future<void> setVolume(double value) async {
    await player.setVolume(value.clamp(0.0, 1.0));
  }

  /// Adds to the end of the queue.
  Future<void> addToQueue(Track track) async {
    final source = await _sourceFor(track);
    await player.addAudioSource(source);
    _notify();
  }

  /// Inserts right after the current track.
  Future<void> playNext(Track track) async {
    final source = await _sourceFor(track);
    final index = (player.currentIndex ?? 0) + 1;
    if (player.sequenceState == null || player.sequenceState!.sequence.isEmpty) {
      await playQueue([track]);
      return;
    }
    await player.insertAudioSource(index, source);
    _notify();
  }

  Future<void> removeFromQueue(int index) async {
    if (player.sequenceState == null) return;
    if (index < 0 || index >= player.sequenceState!.sequence.length) return;
    await player.removeAudioSourceAt(index);
    _notify();
  }

  Future<void> moveInQueue(int from, int to) async {
    await player.moveAudioSource(from, to);
    _notify();
  }

  Future<void> clearQueue() async {
    await player.stop();
    await player.setAudioSources(const [], preload: false);
    _current = null;
    _notify();
  }

  /// Sets the visible track without touching the audio engine. Used by tests
  /// and by the design preview harness.
  @visibleForTesting
  void debugSetCurrent(Track? track, {Duration position = Duration.zero}) {
    _current = track;
    _duration = track?.duration ?? Duration.zero;
    _position = position;
    notifyListeners();
  }

  // --------------------------------------------------------------- sources

  Future<AudioSource> _sourceFor(Track track) async {
    if (track.isLocal) {
      return AudioSource.file(track.uri, tag: track);
    }
    if (track.isPodcast) {
      final episode = track.episodeId == null ? null : store.episode(track.episodeId!);
      final file = episode?.filePath;
      if (file != null && File(file).existsSync()) {
        return AudioSource.file(file, tag: track);
      }
      return AudioSource.uri(Uri.parse(track.uri), tag: track);
    }

    // Links: play the cached copy when we have one, otherwise stream while
    // writing a copy into the cache.
    final cached = track.cacheKey == null ? null : store.cacheEntry(track.cacheKey!);
    if (cached != null && File(cached.path).existsSync()) {
      await cache.touch(cached.key);
      return AudioSource.file(cached.path, tag: track);
    }
    final key = CacheManager.keyFor(track.uri);
    final file = cache.fileFor(key, track.uri);
    await file.parent.create(recursive: true);
    if (track.uri.toLowerCase().contains('.m3u8')) {
      // HLS is a live-ish playlist: play it, do not promise a full offline copy.
      return AudioSource.uri(Uri.parse(track.uri), tag: track);
    }
    return LockCachingAudioSource(Uri.parse(track.uri), cacheFile: file, tag: track);
  }

  /// Watches a streaming link's cache file and registers it once it is whole.
  void _watchCacheProgress(Track track) {
    if (!track.isLink || track.uri.toLowerCase().contains('.m3u8')) return;
    final key = CacheManager.keyFor(track.uri);
    final file = cache.fileFor(key, track.uri);
    var ticks = 0;
    Timer.periodic(const Duration(seconds: 2), (timer) async {
      if (_disposed || _current?.id != track.id) {
        timer.cancel();
        return;
      }
      ticks++;
      try {
        if (!await file.exists()) return;
        final length = await file.length();
        final expected = track.sizeBytes;
        if (expected > 0) {
          _cacheProgress = (length / expected).clamp(0.0, 1.0);
          _notify();
          if (length >= expected * 0.98) {
            timer.cancel();
            await _registerCache(track, key, file);
          }
        } else if (_processing == ProcessingState.completed && length > 0) {
          timer.cancel();
          await _registerCache(track, key, file);
        }
      } catch (_) {
        timer.cancel();
      }
      if (ticks > 900) timer.cancel();
    });
  }

  Future<void> _registerCache(Track track, String key, File file) async {
    await cache.register(
      key: key,
      file: file,
      title: track.title,
      uri: track.uri,
    );
    _cacheProgress = 1;
    _notify();
  }

  /// Called when the queue reaches the end.
  Future<void> _onCompleted() async {
    final track = _current;
    if (track != null) {
      if (track.isLink) {
        final key = CacheManager.keyFor(track.uri);
        final file = cache.fileFor(key, track.uri);
        if (await file.exists()) await _registerCache(track, key, file);
      }
      if (track.isPodcast && track.episodeId != null) {
        final episode = store.episode(track.episodeId!);
        if (episode != null) {
          await store.updateEpisode(
            episode.copyWith(positionMs: 0, played: true, isNew: false),
          );
        }
      }
    }
    await _savePosition(force: true);
    if (_sleepTimer != null) {
      await pause();
      cancelSleepTimer();
    }
  }

  void _startEpisodeTracking() {
    final track = _current;
    if (track == null || !track.isPodcast || track.episodeId == null) return;
    final episode = store.episode(track.episodeId!);
    if (episode == null) return;
    final resume = episode.positionMs;
    if (resume > 5000 && (_position.inSeconds < 3)) {
      unawaited(player.seek(Duration(milliseconds: resume)));
    }
  }

  Future<void> _savePosition({bool force = false}) async {
    final track = _current;
    if (track == null) return;
    if (track.isPodcast && track.episodeId != null) {
      final episode = store.episode(track.episodeId!);
      if (episode == null) return;
      await store.updateEpisode(episode.copyWith(
        positionMs: _position.inMilliseconds,
        played: _duration > Duration.zero &&
            _position.inMilliseconds >= _duration.inMilliseconds - 5000,
        isNew: false,
      ));
    }
    if (force || track.isPodcast) {
      await store.saveResume(ResumeState(
        trackId: track.id,
        positionMs: _position.inMilliseconds,
        queueIds: queue.map((t) => t.id).toList(),
        index: currentIndex,
      ));
    }
  }

  /// Restores the last queue after a cold start, paused.
  Future<bool> restoreResume() async {
    final resume = store.resume;
    if (resume.trackId == null || resume.queueIds.isEmpty) return false;
    final tracks = resume.queueIds
        .map(store.track)
        .whereType<Track>()
        .toList(growable: false);
    if (tracks.isEmpty) return false;
    final index = resume.index.clamp(0, tracks.length - 1);
    final sources = <AudioSource>[];
    for (final track in tracks) {
      sources.add(await _sourceFor(track));
    }
    await player.setAudioSources(
      sources,
      initialIndex: index,
      initialPosition: Duration(milliseconds: resume.positionMs),
      preload: true,
    );
    _current = tracks[index];
    _syncCurrentFromSequence();
    _notify();
    return true;
  }

  // ---------------------------------------------------------------- effects

  Future<void> _applyTrackGain(Track track) async {
    final settings = store.settings;
    final gain = settings.normalizeLoudness ? track.gainDb : 0.0;
    final linear = gain == 0 ? 1.0 : _dbToLinear(gain);
    await player.setVolume(linear.clamp(0.0, 1.0));
    await _applyEffects();
  }

  double _dbToLinear(double db) => _pow10(db / 20);

  double _pow10(double exponent) {
    // Small helper so this file does not need dart:math just for this.
    var result = 1.0;
    var e = exponent;
    final negative = e < 0;
    if (negative) e = -e;
    for (var i = 0; i < e.floor(); i++) {
      result *= 10;
    }
    final fraction = e - e.floor();
    if (fraction > 0) result *= _powApprox(10, fraction);
    return negative ? 1 / result : result;
  }

  double _powApprox(double base, double exponent) {
    // 10^fraction for fraction in [0,1): exp(fraction * ln 10).
    final ln10 = 2.302585092994046;
    final x = exponent * ln10;
    var sum = 1.0;
    var term = 1.0;
    for (var n = 1; n < 12; n++) {
      term *= x / n;
      sum += term;
    }
    return sum;
  }

  Future<void> _applyEffects() async {
    final settings = store.settings;
    final eq = _equalizer;
    if (eq != null) {
      try {
        if (settings.equalizerEnabled) {
          final params = await eq.parameters;
          final gains = settings.equalizerGains;
          for (var i = 0; i < params.bands.length; i++) {
            final gain = i < gains.length ? gains[i] : 0.0;
            await params.bands[i].setGain(gain);
          }
          await eq.setEnabled(true);
        } else {
          await eq.setEnabled(false);
        }
      } catch (_) {}
    }
    final boost = _boost;
    if (boost != null) {
      try {
        if (settings.boostDb > 0) {
          await boost.setTargetGain(settings.boostDb.clamp(0.0, 10.0));
          await boost.setEnabled(true);
        } else {
          await boost.setEnabled(false);
        }
      } catch (_) {}
    }
  }

  Future<void> refreshEffects() => _applyEffects();

  /// Applies the equalizer preset bands by centre frequency.
  Future<void> applyEqualizerPreset(String preset, List<double> gains) async {
    final eq = _equalizer;
    if (eq == null) return;
    try {
      final params = await eq.parameters;
      for (var i = 0; i < params.bands.length; i++) {
        final gain = i < gains.length ? gains[i] : 0.0;
        await params.bands[i].setGain(gain);
      }
      await eq.setEnabled(true);
    } catch (_) {}
  }

  Future<List<double>> equalizerBandFrequencies() async {
    final eq = _equalizer;
    if (eq == null) return const [60, 230, 910, 3600, 14000];
    try {
      final params = await eq.parameters;
      return params.bands.map((b) => b.centerFrequency).toList();
    } catch (_) {
      return const [60, 230, 910, 3600, 14000];
    }
  }

  // ------------------------------------------------------------- sleep timer

  void startSleepTimer(Duration duration) {
    cancelSleepTimer();
    _sleepEndsAt = DateTime.now().add(duration);
    _sleepRemainingSeconds = duration.inSeconds;
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      final remaining = _sleepEndsAt?.difference(DateTime.now()).inSeconds ?? 0;
      _sleepRemainingSeconds = remaining < 0 ? 0 : remaining;
      _notify();
      if (remaining <= 0) {
        timer.cancel();
        _sleepTimer = null;
        await _fadeOutAndPause();
        _sleepEndsAt = null;
      }
    });
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndsAt = null;
    _sleepRemainingSeconds = 0;
    _notify();
  }

  Future<void> _fadeOutAndPause() async {
    final base = store.settings.normalizeLoudness ? 1.0 : 1.0;
    for (var i = 10; i >= 0; i--) {
      await player.setVolume(base * (i / 10));
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    await pause();
    await player.setVolume(base);
  }

  /// MediaItem for the system notification / lock screen.
  MediaItem? get mediaItem {
    final track = _current;
    if (track == null) return null;
    final art = _artUri(track);
    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.artist.isEmpty ? null : track.artist,
      album: track.album.isEmpty ? null : track.album,
      duration: _duration == Duration.zero ? track.duration : _duration,
      artUri: art,
    );
  }

  /// Public wrapper so the media session can publish the same artwork the app
  /// shows; Android reads it for the notification and the HyperOS island.
  Uri? artUriFor(Track track) => _artUri(track);

  Uri? _artUri(Track track) {
    if (track.artPath != null) {
      final f = File(track.artPath!);
      if (f.existsSync()) return Uri.file(p.normalize(f.path));
    }
    if (track.artUrl != null) return Uri.tryParse(track.artUrl!);
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    for (final sub in _subs) {
      sub.cancel();
    }
    _positionSaver?.cancel();
    _sleepTimer?.cancel();
    player.dispose();
    super.dispose();
  }
}
