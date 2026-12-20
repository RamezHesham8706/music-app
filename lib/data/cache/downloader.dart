import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/format.dart';
import '../models/models.dart';
import '../store/app_store.dart';
import 'cache_manager.dart';

class DownloadProgress {
  final String id;
  final int received;
  final int total;
  const DownloadProgress(this.id, this.received, this.total);

  double get fraction => total <= 0 ? 0 : (received / total).clamp(0.0, 1.0);
}

/// Downloads audio to disk: podcast episodes into the downloads folder, and
/// "download now" for a streamed link into the cache.
class Downloader {
  final AppStore store;
  final CacheManager cache;
  final Dio _dio;
  final _progress = StreamController<DownloadProgress>.broadcast();

  Downloader({required this.store, required this.cache, Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(minutes: 10),
              followRedirects: true,
              headers: const {'User-Agent': 'MusicApp/1.0'},
            ));

  Stream<DownloadProgress> get progress => _progress.stream;

  Future<Episode> downloadEpisode(Episode episode) async {
    await store.downloadDir.create(recursive: true);
    final ext = extensionOf(episode.audioUrl);
    final file = File(p.join(
      store.downloadDir.path,
      '${episode.id}.${ext.isEmpty ? 'mp3' : ext}',
    ));
    final tmp = File('${file.path}.part');
    await _dio.download(
      episode.audioUrl,
      tmp.path,
      onReceiveProgress: (received, total) {
        _progress.add(DownloadProgress(episode.id, received, total));
      },
    );
    if (await file.exists()) await file.delete();
    await tmp.rename(file.path);
    final size = await file.length();
    final updated = episode.copyWith(filePath: file.path, sizeBytes: size);
    await store.updateEpisode(updated);
    await cache.register(
      key: CacheManager.keyFor(episode.audioUrl),
      file: file,
      title: episode.title,
      uri: episode.audioUrl,
      isEpisode: true,
      pinned: true,
    );
    return updated;
  }

  /// Pulls a whole link into the cache, for when the user wants it offline
  /// without waiting for it to play through.
  Future<Track?> downloadTrack(Track track) async {
    final key = CacheManager.keyFor(track.uri);
    final file = cache.fileFor(key, track.uri);
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.part');
    try {
      await _dio.download(
        track.uri,
        tmp.path,
        onReceiveProgress: (received, total) {
          _progress.add(DownloadProgress(track.id, received, total));
        },
      );
    } catch (_) {
      return null;
    }
    if (await file.exists()) await file.delete();
    await tmp.rename(file.path);
    await cache.register(
      key: key,
      file: file,
      title: track.title,
      uri: track.uri,
    );
    return store.track(track.id)?.copyWith(cacheKey: key);
  }

  void dispose() {
    _progress.close();
  }
}
