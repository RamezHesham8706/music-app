import 'dart:convert';

/// Where a track came from. Links are streamed and cached; local files are
/// played in place; podcast episodes come from an RSS enclosure.
enum TrackSource { local, link, podcast }

TrackSource trackSourceFromName(String? name) => TrackSource.values.firstWhere(
      (s) => s.name == name,
      orElse: () => TrackSource.local,
    );

/// Audio quality for streaming decisions. There is no server, so nothing is
/// transcoded: the setting decides what we are willing to pull over a metered
/// connection, and what we auto-download.
enum AudioQuality { original, high, balanced, saver }

AudioQuality audioQualityFromName(String? name) => AudioQuality.values.firstWhere(
      (q) => q.name == name,
      orElse: () => AudioQuality.original,
    );

/// Approximate bitrate ceiling per quality, in kbps. 0 means "no ceiling".
int qualityCeilingKbps(AudioQuality q) => switch (q) {
      AudioQuality.original => 0,
      AudioQuality.high => 320,
      AudioQuality.balanced => 192,
      AudioQuality.saver => 128,
    };

enum TrackRepeat { off, all, one }

/// One playable thing: a local file, a direct link, or a podcast episode.
class Track {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String albumId;
  final String uri;
  final TrackSource source;
  final int durationMs;
  final String? artPath;
  final String? artUrl;
  final int trackNumber;
  final int discNumber;
  final int year;
  final DateTime addedAt;
  final DateTime? lastPlayedAt;
  final int playCount;
  final bool favorite;
  final bool pinned;
  final String? cacheKey;
  final double gainDb;
  final int sizeBytes;
  final String? showId;
  final String? episodeId;

  const Track({
    required this.id,
    required this.title,
    this.artist = '',
    this.album = '',
    this.albumId = '',
    required this.uri,
    this.source = TrackSource.local,
    this.durationMs = 0,
    this.artPath,
    this.artUrl,
    this.trackNumber = 0,
    this.discNumber = 0,
    this.year = 0,
    required this.addedAt,
    this.lastPlayedAt,
    this.playCount = 0,
    this.favorite = false,
    this.pinned = false,
    this.cacheKey,
    this.gainDb = 0,
    this.sizeBytes = 0,
    this.showId,
    this.episodeId,
  });

  bool get isLocal => source == TrackSource.local;
  bool get isLink => source == TrackSource.link;
  bool get isPodcast => source == TrackSource.podcast;
  Duration get duration => Duration(milliseconds: durationMs);

  /// Rough bitrate estimate, used by the quality policy for downloaded files.
  int get estimatedKbps =>
      durationMs <= 0 ? 0 : (sizeBytes * 8 / (durationMs / 1000) / 1000).round();

  Track copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    String? albumId,
    String? uri,
    TrackSource? source,
    int? durationMs,
    String? artPath,
    String? artUrl,
    int? trackNumber,
    int? discNumber,
    int? year,
    DateTime? addedAt,
    DateTime? lastPlayedAt,
    int? playCount,
    bool? favorite,
    bool? pinned,
    String? cacheKey,
    double? gainDb,
    int? sizeBytes,
    String? showId,
    String? episodeId,
    bool clearCacheKey = false,
  }) =>
      Track(
        id: id ?? this.id,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        album: album ?? this.album,
        albumId: albumId ?? this.albumId,
        uri: uri ?? this.uri,
        source: source ?? this.source,
        durationMs: durationMs ?? this.durationMs,
        artPath: artPath ?? this.artPath,
        artUrl: artUrl ?? this.artUrl,
        trackNumber: trackNumber ?? this.trackNumber,
        discNumber: discNumber ?? this.discNumber,
        year: year ?? this.year,
        addedAt: addedAt ?? this.addedAt,
        lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
        playCount: playCount ?? this.playCount,
        favorite: favorite ?? this.favorite,
        pinned: pinned ?? this.pinned,
        cacheKey: clearCacheKey ? null : (cacheKey ?? this.cacheKey),
        gainDb: gainDb ?? this.gainDb,
        sizeBytes: sizeBytes ?? this.sizeBytes,
        showId: showId ?? this.showId,
        episodeId: episodeId ?? this.episodeId,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'albumId': albumId,
        'uri': uri,
        'source': source.name,
        'durationMs': durationMs,
        if (artPath != null) 'artPath': artPath,
        if (artUrl != null) 'artUrl': artUrl,
        'trackNumber': trackNumber,
        'discNumber': discNumber,
        'year': year,
        'addedAt': addedAt.toIso8601String(),
        if (lastPlayedAt != null) 'lastPlayedAt': lastPlayedAt!.toIso8601String(),
        'playCount': playCount,
        'favorite': favorite,
        'pinned': pinned,
        if (cacheKey != null) 'cacheKey': cacheKey,
        'gainDb': gainDb,
        'sizeBytes': sizeBytes,
        if (showId != null) 'showId': showId,
        if (episodeId != null) 'episodeId': episodeId,
      };

  static Track fromJson(Map<String, dynamic> j) => Track(
        id: j['id'] as String,
        title: (j['title'] as String?) ?? '',
        artist: (j['artist'] as String?) ?? '',
        album: (j['album'] as String?) ?? '',
        albumId: (j['albumId'] as String?) ?? '',
        uri: (j['uri'] as String?) ?? '',
        source: trackSourceFromName(j['source'] as String?),
        durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
        artPath: j['artPath'] as String?,
        artUrl: j['artUrl'] as String?,
        trackNumber: (j['trackNumber'] as num?)?.toInt() ?? 0,
        discNumber: (j['discNumber'] as num?)?.toInt() ?? 0,
        year: (j['year'] as num?)?.toInt() ?? 0,
        addedAt: DateTime.tryParse((j['addedAt'] as String?) ?? '') ?? DateTime.now(),
        lastPlayedAt: DateTime.tryParse((j['lastPlayedAt'] as String?) ?? ''),
        playCount: (j['playCount'] as num?)?.toInt() ?? 0,
        favorite: (j['favorite'] as bool?) ?? false,
        pinned: (j['pinned'] as bool?) ?? false,
        cacheKey: j['cacheKey'] as String?,
        gainDb: (j['gainDb'] as num?)?.toDouble() ?? 0,
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        showId: j['showId'] as String?,
        episodeId: j['episodeId'] as String?,
      );
}

class Playlist {
  final String id;
  final String name;
  final List<String> trackIds;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Playlist({
    required this.id,
    required this.name,
    this.trackIds = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  Playlist copyWith({
    String? name,
    List<String>? trackIds,
    DateTime? updatedAt,
  }) =>
      Playlist(
        id: id,
        name: name ?? this.name,
        trackIds: trackIds ?? this.trackIds,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'trackIds': trackIds,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  static Playlist fromJson(Map<String, dynamic> j) => Playlist(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? '',
        trackIds: ((j['trackIds'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        createdAt: DateTime.tryParse((j['createdAt'] as String?) ?? '') ?? DateTime.now(),
        updatedAt: DateTime.tryParse((j['updatedAt'] as String?) ?? '') ?? DateTime.now(),
      );
}

class Show {
  final String id;
  final String title;
  final String author;
  final String description;
  final String feedUrl;
  final String? imageUrl;
  final String? etag;
  final String? lastModified;
  final DateTime? lastCheckedAt;
  final DateTime addedAt;
  final bool autoDownload;
  final double speed;

  const Show({
    required this.id,
    required this.title,
    this.author = '',
    this.description = '',
    required this.feedUrl,
    this.imageUrl,
    this.etag,
    this.lastModified,
    this.lastCheckedAt,
    required this.addedAt,
    this.autoDownload = false,
    this.speed = 1.0,
  });

  Show copyWith({
    String? title,
    String? author,
    String? description,
    String? imageUrl,
    String? etag,
    String? lastModified,
    DateTime? lastCheckedAt,
    bool? autoDownload,
    double? speed,
    bool clearEtag = false,
  }) =>
      Show(
        id: id,
        title: title ?? this.title,
        author: author ?? this.author,
        description: description ?? this.description,
        feedUrl: feedUrl,
        imageUrl: imageUrl ?? this.imageUrl,
        etag: clearEtag ? null : (etag ?? this.etag),
        lastModified: clearEtag ? null : (lastModified ?? this.lastModified),
        lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
        addedAt: addedAt,
        autoDownload: autoDownload ?? this.autoDownload,
        speed: speed ?? this.speed,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'description': description,
        'feedUrl': feedUrl,
        if (imageUrl != null) 'imageUrl': imageUrl,
        if (etag != null) 'etag': etag,
        if (lastModified != null) 'lastModified': lastModified,
        if (lastCheckedAt != null) 'lastCheckedAt': lastCheckedAt!.toIso8601String(),
        'addedAt': addedAt.toIso8601String(),
        'autoDownload': autoDownload,
        'speed': speed,
      };

  static Show fromJson(Map<String, dynamic> j) => Show(
        id: j['id'] as String,
        title: (j['title'] as String?) ?? '',
        author: (j['author'] as String?) ?? '',
        description: (j['description'] as String?) ?? '',
        feedUrl: (j['feedUrl'] as String?) ?? '',
        imageUrl: j['imageUrl'] as String?,
        etag: j['etag'] as String?,
        lastModified: j['lastModified'] as String?,
        lastCheckedAt: DateTime.tryParse((j['lastCheckedAt'] as String?) ?? ''),
        addedAt: DateTime.tryParse((j['addedAt'] as String?) ?? '') ?? DateTime.now(),
        autoDownload: (j['autoDownload'] as bool?) ?? false,
        speed: (j['speed'] as num?)?.toDouble() ?? 1.0,
      );
}

class Episode {
  final String id;
  final String showId;
  final String title;
  final String description;
  final String audioUrl;
  final DateTime? publishedAt;
  final int durationMs;
  final String guid;
  final String? filePath;
  final int sizeBytes;
  final int positionMs;
  final bool played;
  final bool isNew;

  const Episode({
    required this.id,
    required this.showId,
    required this.title,
    this.description = '',
    required this.audioUrl,
    this.publishedAt,
    this.durationMs = 0,
    this.guid = '',
    this.filePath,
    this.sizeBytes = 0,
    this.positionMs = 0,
    this.played = false,
    this.isNew = false,
  });

  bool get downloaded => filePath != null;
  double get progress =>
      durationMs <= 0 ? 0 : (positionMs / durationMs).clamp(0.0, 1.0);

  Episode copyWith({
    String? title,
    String? description,
    int? durationMs,
    String? filePath,
    int? sizeBytes,
    int? positionMs,
    bool? played,
    bool? isNew,
    bool clearFile = false,
  }) =>
      Episode(
        id: id,
        showId: showId,
        title: title ?? this.title,
        description: description ?? this.description,
        audioUrl: audioUrl,
        publishedAt: publishedAt,
        durationMs: durationMs ?? this.durationMs,
        guid: guid,
        filePath: clearFile ? null : (filePath ?? this.filePath),
        sizeBytes: sizeBytes ?? this.sizeBytes,
        positionMs: positionMs ?? this.positionMs,
        played: played ?? this.played,
        isNew: isNew ?? this.isNew,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'showId': showId,
        'title': title,
        'description': description,
        'audioUrl': audioUrl,
        if (publishedAt != null) 'publishedAt': publishedAt!.toIso8601String(),
        'durationMs': durationMs,
        'guid': guid,
        if (filePath != null) 'filePath': filePath,
        'sizeBytes': sizeBytes,
        'positionMs': positionMs,
        'played': played,
        'isNew': isNew,
      };

  static Episode fromJson(Map<String, dynamic> j) => Episode(
        id: j['id'] as String,
        showId: (j['showId'] as String?) ?? '',
        title: (j['title'] as String?) ?? '',
        description: (j['description'] as String?) ?? '',
        audioUrl: (j['audioUrl'] as String?) ?? '',
        publishedAt: DateTime.tryParse((j['publishedAt'] as String?) ?? ''),
        durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
        guid: (j['guid'] as String?) ?? '',
        filePath: j['filePath'] as String?,
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        positionMs: (j['positionMs'] as num?)?.toInt() ?? 0,
        played: (j['played'] as bool?) ?? false,
        isNew: (j['isNew'] as bool?) ?? false,
      );
}

/// A file we keep on disk: either a streamed link that finished caching, or a
/// downloaded episode.
class CacheEntry {
  final String key; // sha1 of the source uri
  final String path;
  final int bytes;
  final DateTime lastUsedAt;
  final bool pinned;
  final String title;
  final bool isEpisode;

  const CacheEntry({
    required this.key,
    required this.path,
    required this.bytes,
    required this.lastUsedAt,
    this.pinned = false,
    this.title = '',
    this.isEpisode = false,
  });

  CacheEntry copyWith({
    int? bytes,
    DateTime? lastUsedAt,
    bool? pinned,
    String? path,
  }) =>
      CacheEntry(
        key: key,
        path: path ?? this.path,
        bytes: bytes ?? this.bytes,
        lastUsedAt: lastUsedAt ?? this.lastUsedAt,
        pinned: pinned ?? this.pinned,
        title: title,
        isEpisode: isEpisode,
      );

  Map<String, dynamic> toJson() => {
        'key': key,
        'path': path,
        'bytes': bytes,
        'lastUsedAt': lastUsedAt.toIso8601String(),
        'pinned': pinned,
        'title': title,
        'isEpisode': isEpisode,
      };

  static CacheEntry fromJson(Map<String, dynamic> j) => CacheEntry(
        key: j['key'] as String,
        path: (j['path'] as String?) ?? '',
        bytes: (j['bytes'] as num?)?.toInt() ?? 0,
        lastUsedAt: DateTime.tryParse((j['lastUsedAt'] as String?) ?? '') ?? DateTime.now(),
        pinned: (j['pinned'] as bool?) ?? false,
        title: (j['title'] as String?) ?? '',
        isEpisode: (j['isEpisode'] as bool?) ?? false,
      );
}

class LyricLine {
  final int timeMs;
  final String text;
  const LyricLine(this.timeMs, this.text);
}

class LyricDoc {
  final String trackId;
  final bool synced;
  final List<LyricLine> lines;
  final String source; // 'lrc' | 'lrclib'
  const LyricDoc({
    required this.trackId,
    required this.lines,
    this.synced = true,
    this.source = 'lrc',
  });

  Map<String, dynamic> toJson() => {
        'trackId': trackId,
        'synced': synced,
        'source': source,
        'lines': lines.map((l) => [l.timeMs, l.text]).toList(),
      };

  static LyricDoc fromJson(Map<String, dynamic> j) => LyricDoc(
        trackId: j['trackId'] as String,
        synced: (j['synced'] as bool?) ?? true,
        source: (j['source'] as String?) ?? 'lrc',
        lines: ((j['lines'] as List?) ?? const [])
            .map((e) => LyricLine(
                  (e as List)[0] as int,
                  e[1].toString(),
                ))
            .toList(),
      );
}

/// Everything the user can change. Serialised into the library document so a
/// settings change and a library change land in the same atomic write.
class AppSettings {
  final String language; // 'en' | 'ar'
  final bool followCoverPalette;
  final int cacheLimitBytes;
  final bool autoDownloadWifi;
  final AudioQuality wifiQuality;
  final AudioQuality mobileQuality;
  final bool dataSaver;
  final bool allowStreamOnMobile;
  final bool newEpisodeAlerts;
  final bool equalizerEnabled;
  final String equalizerPreset;
  final List<double> equalizerGains;
  final double boostDb;
  final bool normalizeLoudness;
  final int crossfadeSeconds;
  final double defaultSpeed;
  final int sleepTimerMinutes;
  final bool autoPlayNext;
  final String updateRepo; // 'owner/repo'
  final DateTime? lastUpdateCheckAt;
  final List<String> watchedFolders;

  const AppSettings({
    this.language = 'en',
    this.followCoverPalette = true,
    this.cacheLimitBytes = 8 * 1024 * 1024 * 1024,
    this.autoDownloadWifi = false,
    this.wifiQuality = AudioQuality.original,
    this.mobileQuality = AudioQuality.saver,
    this.dataSaver = false,
    this.allowStreamOnMobile = true,
    this.newEpisodeAlerts = true,
    this.equalizerEnabled = false,
    this.equalizerPreset = 'flat',
    this.equalizerGains = const [],
    this.boostDb = 0,
    this.normalizeLoudness = true,
    this.crossfadeSeconds = 0,
    this.defaultSpeed = 1.0,
    this.sleepTimerMinutes = 0,
    this.autoPlayNext = true,
    this.updateRepo = 'RamezHesham8706/music-app',
    this.lastUpdateCheckAt,
    this.watchedFolders = const [],
  });

  AppSettings copyWith({
    String? language,
    bool? followCoverPalette,
    int? cacheLimitBytes,
    bool? autoDownloadWifi,
    AudioQuality? wifiQuality,
    AudioQuality? mobileQuality,
    bool? dataSaver,
    bool? allowStreamOnMobile,
    bool? newEpisodeAlerts,
    bool? equalizerEnabled,
    String? equalizerPreset,
    List<double>? equalizerGains,
    double? boostDb,
    bool? normalizeLoudness,
    int? crossfadeSeconds,
    double? defaultSpeed,
    int? sleepTimerMinutes,
    bool? autoPlayNext,
    String? updateRepo,
    DateTime? lastUpdateCheckAt,
    List<String>? watchedFolders,
  }) =>
      AppSettings(
        language: language ?? this.language,
        followCoverPalette: followCoverPalette ?? this.followCoverPalette,
        cacheLimitBytes: cacheLimitBytes ?? this.cacheLimitBytes,
        autoDownloadWifi: autoDownloadWifi ?? this.autoDownloadWifi,
        wifiQuality: wifiQuality ?? this.wifiQuality,
        mobileQuality: mobileQuality ?? this.mobileQuality,
        dataSaver: dataSaver ?? this.dataSaver,
        allowStreamOnMobile: allowStreamOnMobile ?? this.allowStreamOnMobile,
        newEpisodeAlerts: newEpisodeAlerts ?? this.newEpisodeAlerts,
        equalizerEnabled: equalizerEnabled ?? this.equalizerEnabled,
        equalizerPreset: equalizerPreset ?? this.equalizerPreset,
        equalizerGains: equalizerGains ?? this.equalizerGains,
        boostDb: boostDb ?? this.boostDb,
        normalizeLoudness: normalizeLoudness ?? this.normalizeLoudness,
        crossfadeSeconds: crossfadeSeconds ?? this.crossfadeSeconds,
        defaultSpeed: defaultSpeed ?? this.defaultSpeed,
        sleepTimerMinutes: sleepTimerMinutes ?? this.sleepTimerMinutes,
        autoPlayNext: autoPlayNext ?? this.autoPlayNext,
        updateRepo: updateRepo ?? this.updateRepo,
        lastUpdateCheckAt: lastUpdateCheckAt ?? this.lastUpdateCheckAt,
        watchedFolders: watchedFolders ?? this.watchedFolders,
      );

  Map<String, dynamic> toJson() => {
        'language': language,
        'followCoverPalette': followCoverPalette,
        'cacheLimitBytes': cacheLimitBytes,
        'autoDownloadWifi': autoDownloadWifi,
        'wifiQuality': wifiQuality.name,
        'mobileQuality': mobileQuality.name,
        'dataSaver': dataSaver,
        'allowStreamOnMobile': allowStreamOnMobile,
        'newEpisodeAlerts': newEpisodeAlerts,
        'equalizerEnabled': equalizerEnabled,
        'equalizerPreset': equalizerPreset,
        'equalizerGains': equalizerGains,
        'boostDb': boostDb,
        'normalizeLoudness': normalizeLoudness,
        'crossfadeSeconds': crossfadeSeconds,
        'defaultSpeed': defaultSpeed,
        'sleepTimerMinutes': sleepTimerMinutes,
        'autoPlayNext': autoPlayNext,
        'updateRepo': updateRepo,
        if (lastUpdateCheckAt != null)
          'lastUpdateCheckAt': lastUpdateCheckAt!.toIso8601String(),
        'watchedFolders': watchedFolders,
      };

  static AppSettings fromJson(Map<String, dynamic> j) => AppSettings(
        language: (j['language'] as String?) ?? 'en',
        followCoverPalette: (j['followCoverPalette'] as bool?) ?? true,
        cacheLimitBytes: (j['cacheLimitBytes'] as num?)?.toInt() ??
            8 * 1024 * 1024 * 1024,
        autoDownloadWifi: (j['autoDownloadWifi'] as bool?) ?? false,
        wifiQuality: audioQualityFromName(j['wifiQuality'] as String?),
        mobileQuality: audioQualityFromName(j['mobileQuality'] as String?) ==
                AudioQuality.original
            ? AudioQuality.saver
            : audioQualityFromName(j['mobileQuality'] as String?),
        dataSaver: (j['dataSaver'] as bool?) ?? false,
        allowStreamOnMobile: (j['allowStreamOnMobile'] as bool?) ?? true,
        newEpisodeAlerts: (j['newEpisodeAlerts'] as bool?) ?? true,
        equalizerEnabled: (j['equalizerEnabled'] as bool?) ?? false,
        equalizerPreset: (j['equalizerPreset'] as String?) ?? 'flat',
        equalizerGains: ((j['equalizerGains'] as List?) ?? const [])
            .map((e) => (e as num).toDouble())
            .toList(),
        boostDb: (j['boostDb'] as num?)?.toDouble() ?? 0,
        normalizeLoudness: (j['normalizeLoudness'] as bool?) ?? true,
        crossfadeSeconds: (j['crossfadeSeconds'] as num?)?.toInt() ?? 0,
        defaultSpeed: (j['defaultSpeed'] as num?)?.toDouble() ?? 1.0,
        sleepTimerMinutes: (j['sleepTimerMinutes'] as num?)?.toInt() ?? 0,
        autoPlayNext: (j['autoPlayNext'] as bool?) ?? true,
        updateRepo: (j['updateRepo'] as String?) ?? 'RamezHesham8706/music-app',
        lastUpdateCheckAt:
            DateTime.tryParse((j['lastUpdateCheckAt'] as String?) ?? ''),
        watchedFolders: ((j['watchedFolders'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
      );

  String encode() => jsonEncode(toJson());
}
