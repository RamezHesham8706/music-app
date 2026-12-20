import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:material_ui/material_ui.dart' show ChangeNotifier;
import 'package:path/path.dart' as p;

import '../../core/utils/format.dart';
import '../models/models.dart';

/// Where playback was when the app last closed, so reopening picks up there.
class ResumeState {
  final String? trackId;
  final int positionMs;
  final List<String> queueIds;
  final int index;

  const ResumeState({
    this.trackId,
    this.positionMs = 0,
    this.queueIds = const [],
    this.index = 0,
  });

  Map<String, dynamic> toJson() => {
        if (trackId != null) 'trackId': trackId,
        'positionMs': positionMs,
        'queueIds': queueIds,
        'index': index,
      };

  static ResumeState fromJson(Map<String, dynamic> j) => ResumeState(
        trackId: j['trackId'] as String?,
        positionMs: (j['positionMs'] as num?)?.toInt() ?? 0,
        queueIds: ((j['queueIds'] as List?) ?? const []).map((e) => e.toString()).toList(),
        index: (j['index'] as num?)?.toInt() ?? 0,
      );
}

/// The whole library: tracks, playlists, podcasts, cached files, lyrics and
/// settings, in one JSON document under the app's support folder.
///
/// A personal library is small (thousands of rows at most), so a single
/// document keeps writes atomic and the code obvious. Everything above this
/// class talks to it through typed methods; nothing else touches the file.
class AppStore extends ChangeNotifier {
  final Directory dir;
  AppStore(this.dir);

  File get _file => File(p.join(dir.path, 'library.json'));
  Directory get cacheDir => Directory(p.join(dir.path, 'cache'));
  Directory get downloadDir => Directory(p.join(dir.path, 'downloads'));

  final Map<String, Track> _tracks = {};
  final Map<String, Playlist> _playlists = {};
  final Map<String, Show> _shows = {};
  final Map<String, Episode> _episodes = {};
  final Map<String, CacheEntry> _cache = {};
  final Map<String, LyricDoc> _lyrics = {};
  AppSettings _settings = const AppSettings();
  ResumeState _resume = const ResumeState();
  bool _loaded = false;
  String? pendingUpdateVersion;
  Timer? _saveTimer;
  bool _dirty = false;

  bool get isLoaded => _loaded;
  AppSettings get settings => _settings;
  ResumeState get resume => _resume;

  Future<void> load() async {
    await dir.create(recursive: true);
    await cacheDir.create(recursive: true);
    await downloadDir.create(recursive: true);
    if (await _file.exists()) {
      try {
        final raw = jsonDecode(await _file.readAsString());
        if (raw is Map<String, dynamic>) {
          for (final t in (raw['tracks'] as List? ?? const [])) {
            final track = Track.fromJson(t as Map<String, dynamic>);
            _tracks[track.id] = track;
          }
          for (final t in (raw['playlists'] as List? ?? const [])) {
            final pl = Playlist.fromJson(t as Map<String, dynamic>);
            _playlists[pl.id] = pl;
          }
          for (final t in (raw['shows'] as List? ?? const [])) {
            final show = Show.fromJson(t as Map<String, dynamic>);
            _shows[show.id] = show;
          }
          for (final t in (raw['episodes'] as List? ?? const [])) {
            final ep = Episode.fromJson(t as Map<String, dynamic>);
            _episodes[ep.id] = ep;
          }
          for (final t in (raw['cache'] as List? ?? const [])) {
            final e = CacheEntry.fromJson(t as Map<String, dynamic>);
            _cache[e.key] = e;
          }
          for (final t in (raw['lyrics'] as List? ?? const [])) {
            final d = LyricDoc.fromJson(t as Map<String, dynamic>);
            _lyrics[d.trackId] = d;
          }
          final s = raw['settings'];
          if (s is Map<String, dynamic>) _settings = AppSettings.fromJson(s);
          final r = raw['resume'];
          if (r is Map<String, dynamic>) _resume = ResumeState.fromJson(r);
        }
      } catch (e, st) {
        // A broken document must not brick the app: keep the bad file aside
        // and start clean.
        final bad = File('${_file.path}.corrupt');
        try {
          await _file.copy(bad.path);
        } catch (_) {}
        debugPrint('library.json could not be read: $e\n$st');
      }
    }
    _loaded = true;
    notifyListeners();
  }

  void _scheduleSave() {
    _dirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(flush());
    });
  }

  /// Writes the document atomically (temp file + rename).
  Future<void> flush() async {
    _saveTimer?.cancel();
    if (!_dirty) return;
    _dirty = false;
    final doc = {
      'version': 1,
      'tracks': _tracks.values.map((t) => t.toJson()).toList(),
      'playlists': _playlists.values.map((t) => t.toJson()).toList(),
      'shows': _shows.values.map((t) => t.toJson()).toList(),
      'episodes': _episodes.values.map((t) => t.toJson()).toList(),
      'cache': _cache.values.map((t) => t.toJson()).toList(),
      'lyrics': _lyrics.values.map((t) => t.toJson()).toList(),
      'settings': _settings.toJson(),
      'resume': _resume.toJson(),
    };
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(jsonEncode(doc), flush: true);
    await tmp.rename(_file.path);
  }

  // ---------------------------------------------------------------- tracks

  List<Track> get tracks => _tracks.values.toList(growable: false);
  Track? track(String? id) => id == null ? null : _tracks[id];
  int get trackCount => _tracks.length;

  Track? trackByUri(String uri) {
    for (final t in _tracks.values) {
      if (t.uri == uri) return t;
    }
    return null;
  }

  Future<void> upsertTrack(Track track) async {
    _tracks[track.id] = track;
    _scheduleSave();
    notifyListeners();
  }

  Future<void> upsertTracks(Iterable<Track> list) async {
    for (final t in list) {
      _tracks[t.id] = t;
    }
    _scheduleSave();
    notifyListeners();
  }

  Future<void> removeTrack(String id) async {
    final t = _tracks.remove(id);
    if (t == null) return;
    for (final pl in _playlists.values) {
      if (pl.trackIds.contains(id)) {
        _playlists[pl.id] =
            pl.copyWith(trackIds: pl.trackIds.where((e) => e != id).toList());
      }
    }
    _scheduleSave();
    notifyListeners();
  }

  Future<void> toggleFavorite(String id) async {
    final t = _tracks[id];
    if (t == null) return;
    _tracks[id] = t.copyWith(favorite: !t.favorite);
    _scheduleSave();
    notifyListeners();
  }

  Future<void> setPinned(String id, bool pinned) async {
    final t = _tracks[id];
    if (t == null) return;
    _tracks[id] = t.copyWith(pinned: pinned);
    _scheduleSave();
    notifyListeners();
  }

  Future<void> setCacheKey(String id, String? key) async {
    final t = _tracks[id];
    if (t == null) return;
    _tracks[id] = key == null
        ? t.copyWith(clearCacheKey: true)
        : t.copyWith(cacheKey: key);
    _scheduleSave();
    notifyListeners();
  }

  Future<void> setTrackGain(String id, double gainDb) async {
    final t = _tracks[id];
    if (t == null) return;
    _tracks[id] = t.copyWith(gainDb: gainDb);
    _scheduleSave();
    notifyListeners();
  }

  /// Records a play: bumps the counter and the timestamp used by
  /// "jump back in" and "most played".
  Future<void> recordPlay(String id) async {
    final t = _tracks[id];
    if (t == null) return;
    _tracks[id] = t.copyWith(
      playCount: t.playCount + 1,
      lastPlayedAt: DateTime.now(),
    );
    _scheduleSave();
    notifyListeners();
  }

  List<Track> get recentlyPlayed {
    final list = _tracks.values.where((t) => t.lastPlayedAt != null).toList()
      ..sort((a, b) => b.lastPlayedAt!.compareTo(a.lastPlayedAt!));
    return list;
  }

  List<Track> get mostPlayed {
    final list = _tracks.values.where((t) => t.playCount > 0).toList()
      ..sort((a, b) => b.playCount.compareTo(a.playCount));
    return list;
  }

  List<Track> get favorites =>
      _tracks.values.where((t) => t.favorite).toList(growable: false);

  List<Track> get downloads => _tracks.values
      .where((t) => t.cacheKey != null || t.isLocal)
      .toList(growable: false);

  List<Track> get localTracks =>
      _tracks.values.where((t) => t.isLocal).toList(growable: false);

  List<Track> get linkTracks =>
      _tracks.values.where((t) => t.isLink).toList(growable: false);

  /// Groups tracks into albums: id, title, artist, art, tracks.
  List<AlbumGroup> get albums {
    final byAlbum = <String, List<Track>>{};
    for (final t in _tracks.values) {
      if (t.isPodcast) continue;
      final key = t.albumId.isNotEmpty
          ? t.albumId
          : (t.album.isNotEmpty ? normalizeForSearch(t.album) : 'single:${t.id}');
      byAlbum.putIfAbsent(key, () => []).add(t);
    }
    final groups = byAlbum.entries.map((e) {
      final list = e.value
        ..sort((a, b) {
          if (a.discNumber != b.discNumber) {
            return a.discNumber.compareTo(b.discNumber);
          }
          return a.trackNumber.compareTo(b.trackNumber);
        });
      final first = list.first;
      return AlbumGroup(
        id: e.key,
        title: first.album.isEmpty ? first.title : first.album,
        artist: first.artist,
        artPath: first.artPath,
        artUrl: first.artUrl,
        tracks: list,
      );
    }).toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return groups;
  }

  List<ArtistGroup> get artists {
    final byArtist = <String, List<Track>>{};
    for (final t in _tracks.values) {
      if (t.isPodcast) continue;
      final key = t.artist.isEmpty ? '' : normalizeForSearch(t.artist);
      byArtist.putIfAbsent(key, () => []).add(t);
    }
    return byArtist.entries
        .map((e) => ArtistGroup(
              name: e.value.first.artist.isEmpty ? '' : e.value.first.artist,
              tracks: e.value,
              artPath: e.value.first.artPath,
              artUrl: e.value.first.artUrl,
            ))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// Substring search across titles, artists, albums and show names.
  List<Track> searchTracks(String query) {
    final q = normalizeForSearch(query);
    if (q.isEmpty) return const [];
    final scored = <(int, Track)>[];
    for (final t in _tracks.values) {
      final title = normalizeForSearch(t.title);
      final artist = normalizeForSearch(t.artist);
      final album = normalizeForSearch(t.album);
      var score = 0;
      if (title.startsWith(q)) {
        score = 100;
      } else if (title.contains(q)) {
        score = 70;
      } else if (artist.contains(q)) {
        score = 50;
      } else if (album.contains(q)) {
        score = 30;
      }
      if (score > 0) scored.add((score, t));
    }
    scored.sort((a, b) {
      final byScore = b.$1.compareTo(a.$1);
      if (byScore != 0) return byScore;
      return a.$2.title.toLowerCase().compareTo(b.$2.title.toLowerCase());
    });
    return scored.map((e) => e.$2).toList();
  }

  List<Show> searchShows(String query) {
    final q = normalizeForSearch(query);
    if (q.isEmpty) return const [];
    return _shows.values
        .where((s) =>
            normalizeForSearch(s.title).contains(q) ||
            normalizeForSearch(s.author).contains(q))
        .toList();
  }

  // ------------------------------------------------------------- playlists

  List<Playlist> get playlists => _playlists.values.toList(growable: false);
  Playlist? playlist(String id) => _playlists[id];

  List<Track> tracksOfPlaylist(String id) {
    final pl = _playlists[id];
    if (pl == null) return const [];
    return pl.trackIds.map((e) => _tracks[e]).whereType<Track>().toList();
  }

  Future<Playlist> createPlaylist(String name, [List<String> ids = const []]) async {
    final now = DateTime.now();
    final pl = Playlist(
      id: 'pl_${now.microsecondsSinceEpoch}',
      name: name,
      trackIds: List.of(ids),
      createdAt: now,
      updatedAt: now,
    );
    _playlists[pl.id] = pl;
    _scheduleSave();
    notifyListeners();
    return pl;
  }

  Future<void> renamePlaylist(String id, String name) async {
    final pl = _playlists[id];
    if (pl == null) return;
    _playlists[id] = pl.copyWith(name: name, updatedAt: DateTime.now());
    _scheduleSave();
    notifyListeners();
  }

  Future<void> deletePlaylist(String id) async {
    _playlists.remove(id);
    _scheduleSave();
    notifyListeners();
  }

  Future<void> addToPlaylist(String id, List<String> trackIds) async {
    final pl = _playlists[id];
    if (pl == null) return;
    final merged = [...pl.trackIds];
    for (final t in trackIds) {
      if (!merged.contains(t)) merged.add(t);
    }
    _playlists[id] = pl.copyWith(trackIds: merged, updatedAt: DateTime.now());
    _scheduleSave();
    notifyListeners();
  }

  Future<void> removeFromPlaylist(String id, String trackId) async {
    final pl = _playlists[id];
    if (pl == null) return;
    _playlists[id] = pl.copyWith(
      trackIds: pl.trackIds.where((e) => e != trackId).toList(),
      updatedAt: DateTime.now(),
    );
    _scheduleSave();
    notifyListeners();
  }

  Future<void> reorderPlaylist(String id, int oldIndex, int newIndex) async {
    final pl = _playlists[id];
    if (pl == null) return;
    final ids = List.of(pl.trackIds);
    if (oldIndex < 0 || oldIndex >= ids.length) return;
    final item = ids.removeAt(oldIndex);
    ids.insert(newIndex.clamp(0, ids.length), item);
    _playlists[id] = pl.copyWith(trackIds: ids, updatedAt: DateTime.now());
    _scheduleSave();
    notifyListeners();
  }

  // -------------------------------------------------------------- podcasts

  List<Show> get shows => _shows.values.toList(growable: false);
  Show? show(String id) => _shows[id];
  Show? showByFeed(String feedUrl) {
    for (final s in _shows.values) {
      if (s.feedUrl == feedUrl) return s;
    }
    return null;
  }

  List<Episode> episodesOf(String showId, {bool newestFirst = true}) {
    final list = _episodes.values.where((e) => e.showId == showId).toList();
    list.sort((a, b) {
      final da = a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db = b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return newestFirst ? db.compareTo(da) : da.compareTo(db);
    });
    return list;
  }

  Episode? episode(String id) => _episodes[id];

  List<Episode> get newEpisodes =>
      _episodes.values.where((e) => e.isNew).toList(growable: false);

  Future<void> upsertShow(Show show) async {
    _shows[show.id] = show;
    _scheduleSave();
    notifyListeners();
  }

  Future<void> removeShow(String id) async {
    _shows.remove(id);
    _episodes.removeWhere((_, e) => e.showId == id);
    _scheduleSave();
    notifyListeners();
  }

  Future<void> upsertEpisodes(Iterable<Episode> list) async {
    for (final e in list) {
      _episodes[e.id] = e;
    }
    _scheduleSave();
    notifyListeners();
  }

  Future<void> upsertEpisode(Episode episode) async {
    _episodes[episode.id] = episode;
    _scheduleSave();
    notifyListeners();
  }

  Future<void> updateEpisode(Episode episode) async {
    _episodes[episode.id] = episode;
    _scheduleSave();
    notifyListeners();
  }

  Future<void> clearNewFlags() async {
    var changed = false;
    for (final e in _episodes.values.toList()) {
      if (e.isNew) {
        _episodes[e.id] = e.copyWith(isNew: false);
        changed = true;
      }
    }
    if (changed) {
      _scheduleSave();
      notifyListeners();
    }
  }

  // ----------------------------------------------------------------- cache

  List<CacheEntry> get cacheEntries => _cache.values.toList(growable: false);
  CacheEntry? cacheEntry(String key) => _cache[key];
  int get cacheBytes => _cache.values.fold(0, (sum, e) => sum + e.bytes);

  Future<void> putCacheEntry(CacheEntry entry) async {
    _cache[entry.key] = entry;
    _scheduleSave();
    notifyListeners();
  }

  Future<void> removeCacheEntry(String key) async {
    _cache.remove(key);
    _scheduleSave();
    notifyListeners();
  }

  // ---------------------------------------------------------------- lyrics

  LyricDoc? lyricsFor(String trackId) => _lyrics[trackId];

  Future<void> setLyrics(LyricDoc doc) async {
    _lyrics[doc.trackId] = doc;
    _scheduleSave();
    notifyListeners();
  }

  Future<void> removeLyrics(String trackId) async {
    _lyrics.remove(trackId);
    _scheduleSave();
    notifyListeners();
  }

  // -------------------------------------------------------------- settings

  Future<void> updateSettings(AppSettings next) async {
    _settings = next;
    _scheduleSave();
    notifyListeners();
  }

  void setPendingUpdate(String? version) {
    pendingUpdateVersion = version;
    notifyListeners();
  }

  Future<void> saveResume(ResumeState state) async {
    _resume = state;
    _scheduleSave();
  }
}

class AlbumGroup {
  final String id;
  final String title;
  final String artist;
  final String? artPath;
  final String? artUrl;
  final List<Track> tracks;
  const AlbumGroup({
    required this.id,
    required this.title,
    required this.artist,
    required this.tracks,
    this.artPath,
    this.artUrl,
  });
}

class ArtistGroup {
  final String name;
  final List<Track> tracks;
  final String? artPath;
  final String? artUrl;
  const ArtistGroup({
    required this.name,
    required this.tracks,
    this.artPath,
    this.artUrl,
  });
}
