import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart' show ProcessingState;
import 'package:material_ui/material_ui.dart' show Color;

import '../data/models/models.dart';
import '../data/store/app_store.dart';
import 'playback_controller.dart';

/// Bridges [PlaybackController] to the Android media session: the notification,
/// the lock screen and headphone buttons all go through here.
class MusicAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  final PlaybackController controller;
  final AppStore store;
  final List<StreamSubscription<dynamic>> _subs = [];

  MusicAudioHandler({required this.controller, required this.store}) {
    _wire();
  }

  void _wire() {
    _subs.add(controller.player.playbackEventStream.listen((_) => _publish()));
    _subs.add(controller.player.playerStateStream.listen((state) {
      _publish();
      if (state.processingState == ProcessingState.completed) {
        playbackState.add(playbackState.value.copyWith(
          processingState: AudioProcessingState.completed,
          playing: false,
        ));
      }
    }));
    _subs.add(controller.player.sequenceStateStream.listen((_) => _publish()));
    _publish();
  }

  void _publish() {
    final item = controller.mediaItem;
    if (item != null) {
      mediaItem.add(item);
    }
    final tracks = controller.queue;
    final index = controller.currentIndex;
    if (tracks.isNotEmpty) {
      queue.add(tracks
          .map((t) => MediaItem(
                id: t.id,
                title: t.title,
                artist: t.artist.isEmpty ? null : t.artist,
                album: t.album.isEmpty ? null : t.album,
                duration: t.duration,
                artUri: controller.artUriFor(t),
              ))
          .toList());
    }
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (controller.playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
        MediaControl(
          action: _favoriteAction,
          androidIcon: 'drawable/ic_favorite',
          label: (controller.current?.favorite ?? false)
              ? 'Remove from favorites'
              : 'Add to favorites',
        ),
      ],
      systemActions: const {MediaAction.seek},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: _processingState(controller.processing),
      playing: controller.playing,
      updatePosition: controller.position,
      bufferedPosition: controller.buffered,
      speed: controller.speed,
      queueIndex: index >= 0 ? index : null,
      repeatMode: _repeatMode(controller.repeat),
      shuffleMode: controller.shuffle
          ? AudioServiceShuffleMode.all
          : AudioServiceShuffleMode.none,
    ));
  }

  static AudioProcessingState _processingState(ProcessingState state) {
    if (state == ProcessingState.loading) return AudioProcessingState.loading;
    if (state == ProcessingState.buffering) return AudioProcessingState.buffering;
    if (state == ProcessingState.ready) return AudioProcessingState.ready;
    if (state == ProcessingState.completed) return AudioProcessingState.completed;
    return AudioProcessingState.idle;
  }

  static AudioServiceRepeatMode _repeatMode(TrackRepeat repeat) {
    if (repeat == TrackRepeat.all) return AudioServiceRepeatMode.all;
    if (repeat == TrackRepeat.one) return AudioServiceRepeatMode.one;
    return AudioServiceRepeatMode.none;
  }

  // ------------------------------------------------------- session controls

  @override
  Future<void> play() => controller.toggle();

  @override
  Future<void> pause() => controller.pause();

  @override
  Future<void> seek(Duration position) => controller.seek(position);

  @override
  Future<void> skipToNext() => controller.next();

  @override
  Future<void> skipToPrevious() => controller.previous();

  @override
  Future<void> stop() async {
    await controller.pause();
    await super.stop();
  }

  /// Custom media control: the heart on the notification and in the island.
  static const String _favoriteAction = 'favorite';

  @override
  Future<dynamic> customAction(String name, [Map<String, dynamic>? extras]) async {
    if (name == _favoriteAction) {
      final track = controller.current;
      if (track != null) {
        await store.toggleFavorite(track.id);
        _publish();
      }
      return;
    }
    return super.customAction(name, extras);
  }

  Future<void> dispose() async {
    for (final sub in _subs) {
      await sub.cancel();
    }
  }
}

/// AudioServiceConfig used on Android so the notification matches the app.
const audioServiceConfig = AudioServiceConfig(
  androidNotificationChannelId: 'com.ramez.music.playback',
  androidNotificationChannelName: 'Playback',
  androidNotificationChannelDescription: 'Playback controls for the music player',
  androidNotificationOngoing: true,
  androidStopForegroundOnPause: true,
  notificationColor: Color(0xFF240205),
  androidNotificationIcon: 'mipmap/ic_launcher',
);
