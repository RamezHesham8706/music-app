import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:xml/xml.dart';

import '../models/models.dart';
import '../store/app_store.dart';
import '../notifications/podcast_notifier.dart';
import '../../core/utils/format.dart';

class PodcastSearchResult {
  final String title;
  final String author;
  final String feedUrl;
  final String? imageUrl;
  const PodcastSearchResult({
    required this.title,
    required this.author,
    required this.feedUrl,
    this.imageUrl,
  });
}

class FeedFetch {
  final Show? show;
  final List<Episode> episodes;
  final bool notModified;
  final String? etag;
  final String? lastModified;
  final String? error;

  const FeedFetch({
    this.show,
    this.episodes = const [],
    this.notModified = false,
    this.etag,
    this.lastModified,
    this.error,
  });
}

/// Reads podcast RSS/Atom feeds and the iTunes search directory.
///
/// Feeds are fetched conditionally (ETag / Last-Modified) so an unchanged feed
/// costs one 304 and no bandwidth.
class RssService {
  final Dio _dio;
  RssService({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              headers: const {
                'User-Agent': 'MusicApp/1.0 (+personal podcast player)',
                'Accept': 'application/rss+xml, application/xml, text/xml, */*',
              },
              validateStatus: (code) => code != null && code < 500,
            ));

  Future<FeedFetch> fetchFeed(
    String feedUrl, {
    String? etag,
    String? lastModified,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        feedUrl,
        options: Options(
          responseType: ResponseType.plain,
          headers: {
            if (etag != null) 'If-None-Match': etag,
            if (lastModified != null) 'If-Modified-Since': lastModified,
          },
        ),
      );
      if (response.statusCode == 304) {
        return const FeedFetch(notModified: true);
      }
      final body = response.data;
      if (body is! String || body.trim().isEmpty) {
        return const FeedFetch(error: 'empty');
      }
      final parsed = parseFeed(body, feedUrl);
      return FeedFetch(
        show: parsed.show,
        episodes: parsed.episodes,
        etag: response.headers.value('etag'),
        lastModified: response.headers.value('last-modified'),
      );
    } catch (e) {
      return FeedFetch(error: '$e');
    }
  }

  /// Parses RSS 2.0 and Atom feeds. Every field has a fallback: feeds in the
  /// wild are messy.
  FeedFetch parseFeed(String body, String feedUrl) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(body);
    } catch (e) {
      return FeedFetch(error: 'bad-xml');
    }

    XmlElement? root;
    for (final candidate in ['channel', 'feed']) {
      final found = doc.findAllElements('*').where((e) => e.name.local == candidate);
      if (found.isNotEmpty) {
        root = found.first;
        break;
      }
    }
    root ??= doc.rootElement;

    String textOf(XmlElement parent, List<String> names) {
      for (final name in names) {
        for (final child in parent.children.whereType<XmlElement>()) {
          if (child.name.local == name) {
            final value = child.innerText.trim();
            if (value.isNotEmpty) return value;
          }
        }
      }
      return '';
    }

    XmlElement? elementOf(XmlElement parent, List<String> names) {
      for (final name in names) {
        for (final child in parent.children.whereType<XmlElement>()) {
          if (child.name.local == name) return child;
        }
      }
      return null;
    }

    final title = textOf(root, ['title']);
    final author = textOf(root, ['itunes:author', 'author', 'managingEditor', 'creator']);
    final description = textOf(root, ['description', 'subtitle', 'summary']);
    final imageEl = elementOf(root, ['image', 'itunes:image']);
    String? imageUrl;
    if (imageEl != null) {
      imageUrl = imageEl.getAttribute('href') ??
          elementOf(imageEl, ['url'])?.innerText.trim();
      if (imageUrl != null && imageUrl.isEmpty) imageUrl = null;
    }

    final show = Show(
      id: 'sh_${_stableId(feedUrl)}',
      title: title.isEmpty ? feedUrl : title,
      author: author,
      description: _stripHtml(description),
      feedUrl: feedUrl,
      imageUrl: imageUrl,
      addedAt: DateTime.now(),
    );

    final items = <XmlElement>[];
    for (final e in root.children.whereType<XmlElement>()) {
      if (e.name.local == 'item' || e.name.local == 'entry') items.add(e);
    }

    final episodes = <Episode>[];
    for (final item in items) {
      final epTitle = textOf(item, ['title']);
      final enclosure = elementOf(item, ['enclosure', 'link']);
      var audioUrl = enclosure?.getAttribute('url') ?? '';
      if (audioUrl.isEmpty && enclosure != null) {
        final rel = enclosure.getAttribute('rel');
        final type = enclosure.getAttribute('type') ?? '';
        final href = enclosure.getAttribute('href') ?? '';
        if (href.isNotEmpty && (rel == null || rel == 'enclosure') &&
            (type.contains('audio') || looksLikeAudio(href))) {
          audioUrl = href;
        }
      }
      if (audioUrl.isEmpty) continue;

      final guid = textOf(item, ['guid', 'id']);
      final pubRaw = textOf(item, ['pubDate', 'published', 'updated']);
      final durationRaw = textOf(item, ['itunes:duration', 'duration']);
      final lengthRaw = enclosure?.getAttribute('length') ?? '';
      final desc = textOf(item, ['description', 'summary', 'content:encoded']);

      episodes.add(Episode(
        id: 'ep_${_stableId(guid.isNotEmpty ? guid : audioUrl)}',
        showId: show.id,
        title: epTitle.isEmpty ? 'Episode' : epTitle,
        description: _stripHtml(desc),
        audioUrl: audioUrl,
        publishedAt: _parseDate(pubRaw),
        durationMs: _parseDuration(durationRaw),
        guid: guid,
        sizeBytes: int.tryParse(lengthRaw) ?? 0,
      ));
    }

    return FeedFetch(show: show, episodes: episodes);
  }

  Future<List<PodcastSearchResult>> search(String term, {int limit = 25}) async {
    if (term.trim().isEmpty) return const [];
    try {
      final response = await _dio.get<dynamic>(
        'https://itunes.apple.com/search',
        queryParameters: {
          'term': term.trim(),
          'entity': 'podcast',
          'limit': '$limit',
        },
      );
      final data = response.data;
      final decoded = data is String ? jsonDecode(data) : data;
      final results = (decoded is Map ? decoded['results'] : null) as List?;
      if (results == null) return const [];
      return results
          .whereType<Map>()
          .map((r) => PodcastSearchResult(
                title: (r['collectionName'] ?? r['trackName'] ?? '').toString(),
                author: (r['artistName'] ?? '').toString(),
                feedUrl: (r['feedUrl'] ?? '').toString(),
                imageUrl: (r['artworkUrl600'] ?? r['artworkUrl100'])?.toString(),
              ))
          .where((r) => r.feedUrl.startsWith('http'))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static String _stableId(String input) {
    var hash = 0;
    for (final unit in input.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  static String _stripHtml(String input) => input
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll(RegExp(r'&nbsp;'), ' ')
      .replaceAll(RegExp(r'&amp;'), '&')
      .replaceAll(RegExp(r'&quot;'), '"')
      .replaceAll(RegExp(r'&#39;'), "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static DateTime? _parseDate(String raw) {
    if (raw.isEmpty) return null;
    final direct = DateTime.tryParse(raw);
    if (direct != null) return direct;
    final match = RegExp(
      r'(\d{1,2})\s+(\w{3})[a-z]*\s+(\d{2,4})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([+-]\d{4}|[A-Z]{1,4})?',
    ).firstMatch(raw);
    if (match == null) return null;
    const months = {
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
      'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
    };
    final month = months[match.group(2)!.toLowerCase()];
    if (month == null) return null;
    var year = int.parse(match.group(3)!);
    if (year < 100) year += 2000;
    return DateTime.utc(
      year,
      month,
      int.parse(match.group(1)!),
      int.parse(match.group(4)!),
      int.parse(match.group(5)!),
      int.tryParse(match.group(6) ?? '') ?? 0,
    );
  }

  static int _parseDuration(String raw) {
    if (raw.isEmpty) return 0;
    if (raw.contains(':')) {
      final parts = raw.split(':').map((e) => int.tryParse(e.trim()) ?? 0).toList();
      var seconds = 0;
      for (final part in parts) {
        seconds = seconds * 60 + part;
      }
      return seconds * 1000;
    }
    final seconds = int.tryParse(raw);
    return seconds == null ? 0 : seconds * 1000;
  }
}

/// Refreshes every followed feed and reports what is new.
class PodcastSync {
  final AppStore store;
  final RssService rss;
  final PodcastNotifier notifier;
  Timer? _timer;

  PodcastSync({required this.store, required this.rss, required this.notifier});

  static const refreshInterval = Duration(hours: 6);

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(refreshInterval, (_) {
      unawaited(refreshAll());
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Adds a feed by URL and returns the stored show.
  Future<Show?> addFeed(String feedUrl) async {
    final fetched = await rss.fetchFeed(feedUrl);
    final show = fetched.show;
    if (show == null) return null;
    final existing = store.showByFeed(feedUrl);
    final stored = (existing ?? show).copyWith(
      title: show.title,
      author: show.author,
      description: show.description,
      imageUrl: show.imageUrl,
      etag: fetched.etag,
      lastModified: fetched.lastModified,
      lastCheckedAt: DateTime.now(),
    );
    await store.upsertShow(stored);
    await store.upsertEpisodes(
      fetched.episodes.map((e) => e.copyWith(isNew: false)),
    );
    return stored;
  }

  Future<int> refreshAll({bool announce = true}) async {
    var newCount = 0;
    for (final show in store.shows) {
      newCount += await refreshShow(show, announce: announce);
    }
    return newCount;
  }

  /// Returns how many episodes were new.
  Future<int> refreshShow(Show show, {bool announce = true}) async {
    final fetched = await rss.fetchFeed(
      show.feedUrl,
      etag: show.etag,
      lastModified: show.lastModified,
    );
    if (fetched.error != null) {
      return 0;
    }
    if (fetched.notModified) {
      await store.upsertShow(show.copyWith(lastCheckedAt: DateTime.now()));
      return 0;
    }

    final known = {for (final e in store.episodesOf(show.id)) e.id};
    final incoming = <Episode>[];
    var newCount = 0;
    for (final ep in fetched.episodes) {
      if (known.contains(ep.id)) continue;
      newCount++;
      incoming.add(ep.copyWith(isNew: true));
    }

    final refreshed = fetched.show!;
    await store.upsertShow(show.copyWith(
      title: refreshed.title,
      author: refreshed.author,
      description: refreshed.description,
      imageUrl: refreshed.imageUrl,
      etag: fetched.etag,
      lastModified: fetched.lastModified,
      lastCheckedAt: DateTime.now(),
    ));
    if (incoming.isNotEmpty) {
      await store.upsertEpisodes(incoming);
    }

    if (newCount > 0 && announce && store.settings.newEpisodeAlerts) {
      final latest = incoming.first;
      await notifier.showNewEpisode(show: show, episode: latest, count: newCount);
    }
    return newCount;
  }
}
