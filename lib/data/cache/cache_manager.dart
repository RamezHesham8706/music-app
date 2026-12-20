import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/format.dart';
import '../models/models.dart';
import '../store/app_store.dart';

/// Owns everything kept on disk for playback: streamed links that finished
/// caching, and downloaded podcast episodes.
///
/// The cache has a user-chosen ceiling (8 GB by default) and evicts the least
/// recently used files first. Pinned tracks, liked tracks and downloaded
/// episodes are never evicted automatically.
class CacheManager {
  final AppStore store;
  CacheManager(this.store);

  static String keyFor(String uri) => sha1.convert(utf8.encode(uri)).toString();

  File fileFor(String key, String uri) {
    final ext = extensionOf(uri);
    return File(p.join(store.cacheDir.path, '$key.${ext.isEmpty ? 'bin' : ext}'));
  }

  File artFileFor(String key) => File(p.join(store.cacheDir.path, 'art', '$key.img'));

  Future<CacheEntry> register({
    required String key,
    required File file,
    required String title,
    required String uri,
    bool isEpisode = false,
    bool pinned = false,
  }) async {
    final size = await file.length();
    final entry = CacheEntry(
      key: key,
      path: file.path,
      bytes: size,
      lastUsedAt: DateTime.now(),
      pinned: pinned,
      title: title,
      isEpisode: isEpisode,
    );
    await store.putCacheEntry(entry);
    if (!isEpisode) {
      final track = store.trackByUri(uri);
      if (track != null) await store.setCacheKey(track.id, key);
    }
    await enforceLimit();
    return entry;
  }

  Future<void> touch(String key) async {
    final entry = store.cacheEntry(key);
    if (entry == null) return;
    await store.putCacheEntry(entry.copyWith(lastUsedAt: DateTime.now()));
  }

  Future<void> setPinned(String key, bool pinned) async {
    final entry = store.cacheEntry(key);
    if (entry == null) return;
    await store.putCacheEntry(entry.copyWith(pinned: pinned));
    final track = store.tracks.where((t) => t.cacheKey == key).firstOrNull;
    if (track != null) await store.setPinned(track.id, pinned);
  }

  /// Drops files whose record points at something that no longer exists and
  /// fixes up sizes for files that changed.
  Future<void> syncWithDisk() async {
    for (final entry in store.cacheEntries) {
      final f = File(entry.path);
      if (!await f.exists()) {
        await store.removeCacheEntry(entry.key);
        continue;
      }
      final size = await f.length();
      if (size != entry.bytes) {
        await store.putCacheEntry(entry.copyWith(bytes: size));
      }
    }
  }

  /// Evicts least-recently-used files until the cache is under its ceiling.
  Future<int> enforceLimit() async {
    final limit = store.settings.cacheLimitBytes;
    if (limit <= 0) return 0;
    var total = store.cacheBytes;
    if (total <= limit) return 0;

    final protectedKeys = <String>{
      for (final t in store.tracks)
        if (t.pinned || t.favorite) if (t.cacheKey != null) t.cacheKey!,
    };
    final evictable = store.cacheEntries
        .where((e) => !e.pinned && !e.isEpisode && !protectedKeys.contains(e.key))
        .toList()
      ..sort((a, b) => a.lastUsedAt.compareTo(b.lastUsedAt));

    var freed = 0;
    for (final entry in evictable) {
      if (total <= limit) break;
      freed += await _deleteEntry(entry);
      total = store.cacheBytes;
    }
    return freed;
  }

  Future<int> clearAll({bool keepPinned = true}) async {
    var freed = 0;
    for (final entry in store.cacheEntries.toList()) {
      if (keepPinned && (entry.pinned || entry.isEpisode)) continue;
      freed += await _deleteEntry(entry);
    }
    return freed;
  }

  Future<int> clearOld({int days = 30}) async {
    final cutoff = DateTime.now().subtract(Duration(days: days));
    var freed = 0;
    for (final entry in store.cacheEntries.toList()) {
      if (entry.pinned || entry.isEpisode) continue;
      if (entry.lastUsedAt.isAfter(cutoff)) continue;
      freed += await _deleteEntry(entry);
    }
    return freed;
  }

  Future<int> deleteKey(String key) async {
    final entry = store.cacheEntry(key);
    if (entry == null) return 0;
    return _deleteEntry(entry);
  }

  Future<int> _deleteEntry(CacheEntry entry) async {
    final f = File(entry.path);
    var freed = 0;
    try {
      if (await f.exists()) {
        freed = await f.length();
        await f.delete();
      }
    } catch (_) {
      // File already gone or locked; the record still goes away.
    }
    await store.removeCacheEntry(entry.key);
    final track = store.tracks.where((t) => t.cacheKey == entry.key).firstOrNull;
    if (track != null) await store.setCacheKey(track.id, null);
    return freed;
  }

  /// Local files we downloaded as podcast episodes live outside the LRU cache;
  /// removing one clears the episode's downloaded flag.
  Future<void> deleteEpisodeFile(Episode episode) async {
    if (episode.filePath == null) return;
    final f = File(episode.filePath!);
    try {
      if (await f.exists()) await f.delete();
    } catch (_) {}
    await store.updateEpisode(episode.copyWith(clearFile: true, positionMs: 0));
    final key = CacheManager.keyFor(episode.audioUrl);
    await store.removeCacheEntry(key);
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
