import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../../core/utils/format.dart';
import '../models/models.dart';
import '../store/app_store.dart';

class LinkImportResult {
  final String url;
  final bool ok;
  final String? error;
  final Track? track;
  const LinkImportResult({
    required this.url,
    required this.ok,
    this.error,
    this.track,
  });
}

/// Adds direct audio links. A link plays immediately and caches itself while
/// it plays (see PlaybackController), so this class only has to check that the
/// link is really audio and give it a sensible name.
class LinkImporter {
  final AppStore store;
  final Dio _dio;
  LinkImporter(this.store, {Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 20),
              followRedirects: true,
              maxRedirects: 6,
              headers: const {'User-Agent': 'MusicApp/1.0'},
              validateStatus: (code) => code != null && code < 500,
            ));

  static const _audioTypes = [
    'audio/',
    'video/mp4',
    'application/octet-stream',
    'application/ogg',
    'application/vnd.apple.mpegurl',
    'application/x-mpegurl',
    'audio/mpegurl',
  ];

  /// Accepts pasted text with one or more links, one per line.
  Future<List<LinkImportResult>> addFromText(String text) async {
    final candidates = <String>[];
    for (final raw in text.split(RegExp(r'[\s,]+'))) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final uri = Uri.tryParse(trimmed);
      if (uri == null) continue;
      if (uri.scheme != 'http' && uri.scheme != 'https') continue;
      if (!candidates.contains(trimmed)) candidates.add(trimmed);
    }
    final results = <LinkImportResult>[];
    for (final url in candidates) {
      results.add(await addOne(url));
    }
    return results;
  }

  Future<LinkImportResult> addOne(String url) async {
    final existing = store.trackByUri(url);
    if (existing != null) {
      return LinkImportResult(url: url, ok: true, track: existing);
    }

    Response<dynamic>? head;
    try {
      head = await _dio.head<dynamic>(url);
    } catch (_) {
      // Many hosts refuse HEAD; a small ranged GET tells us the same thing.
      try {
        head = await _dio.get<dynamic>(
          url,
          options: Options(
            responseType: ResponseType.stream,
            headers: const {'Range': 'bytes=0-1'},
          ),
        );
      } catch (e) {
        return LinkImportResult(url: url, ok: false, error: 'unreachable');
      }
    }

    final headers = head.headers;
    final contentType = (headers.value('content-type') ?? '').toLowerCase();
    final length = int.tryParse(headers.value('content-length') ?? '') ?? 0;
    final isAudio = _audioTypes.any(contentType.contains) ||
        looksLikeAudio(url) ||
        url.toLowerCase().contains('.m3u8');

    if (!isAudio && contentType.contains('text/html')) {
      return LinkImportResult(url: url, ok: false, error: 'not-audio');
    }
    if (head.statusCode != null && head.statusCode! >= 400) {
      return LinkImportResult(url: url, ok: false, error: 'http-${head.statusCode}');
    }

    final track = Track(
      id: 'lk_${sha1.convert(utf8.encode(url)).toString().substring(0, 16)}',
      title: titleFromUrl(url),
      uri: url,
      source: TrackSource.link,
      addedAt: DateTime.now(),
      sizeBytes: length,
    );
    await store.upsertTrack(track);
    return LinkImportResult(url: url, ok: true, track: track);
  }

  /// "Artist - Title" when the file name carries it, otherwise the last path
  /// segment with the extension and URL escapes cleaned up.
  static String titleFromUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    var name = uri.pathSegments.isEmpty ? uri.host : uri.pathSegments.last;
    name = Uri.decodeComponent(name);
    final dot = name.lastIndexOf('.');
    if (dot > 0) name = name.substring(0, dot);
    name = name.replaceAll('_', ' ').replaceAll('+', ' ').trim();
    name = name.replaceAll(RegExp(r'\s{2,}'), ' ');
    return name.isEmpty ? uri.host : name;
  }

  /// Best-effort metadata from a downloaded file name.
  static (String artist, String title) splitArtistTitle(String raw) {
    final match = RegExp(r'^(.*?)\s+[-–—]\s+(.*)$').firstMatch(raw);
    if (match != null) {
      return (match.group(1)!.trim(), match.group(2)!.trim());
    }
    return ('', raw);
  }
}
