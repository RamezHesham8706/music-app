import 'dart:convert';

import 'package:dio/dio.dart';

import '../models/models.dart';
import '../store/app_store.dart';

/// Parses .lrc files (timestamped) and plain text lyrics.
///
/// A line may carry several timestamps ("[00:12.00][01:20.00]chorus"), and
/// metadata tags like [ar:...] are skipped.
LyricDoc parseLrc(String raw, {required String trackId, String source = 'lrc'}) {
  final lines = <LyricLine>[];
  final timeTag = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
  var sawTimestamp = false;

  for (final rawLine in const LineSplitter().convert(raw)) {
    final matches = timeTag.allMatches(rawLine).toList();
    if (matches.isEmpty) {
      final text = rawLine.trim();
      if (text.isEmpty) continue;
      // Metadata such as [ar:Artist] never matches timeTag, but only keep
      // plain lines when the file has no timestamps at all.
      lines.add(LyricLine(-1, text));
      continue;
    }
    sawTimestamp = true;
    final text = rawLine.substring(matches.last.end).trim();
    for (final m in matches) {
      final minutes = int.parse(m.group(1)!);
      final seconds = int.parse(m.group(2)!);
      final fraction = m.group(3);
      var ms = 0;
      if (fraction != null) {
        ms = fraction.length == 3
            ? int.parse(fraction)
            : int.parse(fraction.padRight(3, '0'));
      }
      lines.add(LyricLine(minutes * 60000 + seconds * 1000 + ms, text));
    }
  }

  if (!sawTimestamp) {
    // Unsynchronised: keep the text, no timings.
    final plain = lines.where((l) => l.timeMs == -1).toList();
    return LyricDoc(trackId: trackId, lines: plain, synced: false, source: source);
  }

  final timed = lines.where((l) => l.timeMs >= 0).toList()
    ..sort((a, b) => a.timeMs.compareTo(b.timeMs));
  return LyricDoc(trackId: trackId, lines: timed, synced: true, source: source);
}

/// Index of the line that should be highlighted at [positionMs].
int lyricIndexAt(List<LyricLine> lines, int positionMs) {
  if (lines.isEmpty) return -1;
  var lo = 0;
  var hi = lines.length - 1;
  var result = -1;
  while (lo <= hi) {
    final mid = (lo + hi) ~/ 2;
    if (lines[mid].timeMs <= positionMs) {
      result = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return result;
}

/// LRCLIB: free, no key, no account.
class LrclibClient {
  final Dio _dio;
  LrclibClient({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 20),
              headers: const {'User-Agent': 'MusicApp/1.0 (personal use)'},
              validateStatus: (code) => code != null && code < 500,
            ));

  Future<LyricDoc?> lookup(Track track) async {
    final artist = track.artist.trim();
    final title = track.title.trim();
    if (title.isEmpty) return null;
    final duration = track.durationMs > 0 ? '${track.durationMs ~/ 1000}' : null;

    // Exact match first.
    try {
      final response = await _dio.get<dynamic>(
        'https://lrclib.net/api/get',
        queryParameters: {
          'track_name': title,
          if (artist.isNotEmpty) 'artist_name': artist,
          if (track.album.isNotEmpty) 'album_name': track.album,
          if (duration != null) 'duration': duration,
        },
      );
      if (response.statusCode == 200 && response.data is Map) {
        final doc = _fromJson(response.data as Map, track.id);
        if (doc != null) return doc;
      }
    } catch (_) {}

    // Fall back to search, then take the closest duration.
    try {
      final response = await _dio.get<dynamic>(
        'https://lrclib.net/api/search',
        queryParameters: {
          'track_name': title,
          if (artist.isNotEmpty) 'artist_name': artist,
        },
      );
      final data = response.data;
      if (data is List && data.isNotEmpty) {
        Map? best;
        var bestDelta = double.infinity;
        for (final item in data.whereType<Map>()) {
          final candidateDuration = (item['duration'] as num?)?.toDouble() ?? 0;
          final delta = duration == null
              ? 0.0
              : (candidateDuration - (track.durationMs / 1000)).abs().toDouble();
          if (delta < bestDelta) {
            bestDelta = delta;
            best = item;
          }
        }
        if (best != null) return _fromJson(best, track.id);
      }
    } catch (_) {}
    return null;
  }

  LyricDoc? _fromJson(Map json, String trackId) {
    final synced = (json['syncedLyrics'] as String?)?.trim();
    if (synced != null && synced.isNotEmpty) {
      final doc = parseLrc(synced, trackId: trackId, source: 'lrclib');
      if (doc.lines.isNotEmpty) return doc;
    }
    final plain = (json['plainLyrics'] as String?)?.trim();
    if (plain != null && plain.isNotEmpty) {
      final lines = const LineSplitter()
          .convert(plain)
          .where((l) => l.trim().isNotEmpty)
          .map((l) => LyricLine(-1, l.trim()))
          .toList();
      return LyricDoc(trackId: trackId, lines: lines, synced: false, source: 'lrclib');
    }
    return null;
  }
}
