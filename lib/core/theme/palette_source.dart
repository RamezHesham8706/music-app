import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../../data/models/models.dart';

/// Loads the bytes of whatever image represents a track, for the palette
/// engine: a local cover file first, then a network cover, then nothing.
class PaletteSource {
  final Dio _dio;
  final Map<String, Uint8List?> _bytesCache = {};
  PaletteSource({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 12),
              responseType: ResponseType.bytes,
              headers: const {'User-Agent': 'MusicApp/1.0'},
            ));

  String? keyFor(Track? track) {
    if (track == null) return null;
    if (track.artPath != null) return 'f:${track.artPath}';
    if (track.artUrl != null) return 'u:${track.artUrl}';
    return null;
  }

  Future<Uint8List?> bytesFor(Track? track) async {
    final key = keyFor(track);
    if (key == null) return null;
    if (_bytesCache.containsKey(key)) return _bytesCache[key];
    Uint8List? bytes;
    try {
      if (key.startsWith('f:')) {
        final file = File(track!.artPath!);
        if (await file.exists()) {
          bytes = await file.readAsBytes();
        }
      } else {
        final response = await _dio.get<List<int>>(track!.artUrl!);
        final data = response.data;
        if (data != null) bytes = Uint8List.fromList(data);
      }
    } catch (_) {
      bytes = null;
    }
    // Keep the cache small: covers are big and the palette is all we need.
    if (_bytesCache.length > 12) _bytesCache.clear();
    _bytesCache[key] = bytes;
    return bytes;
  }

  Future<Uint8List?> bytesForPath(String? path) async {
    if (path == null) return null;
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  static String? normalizePath(String? path) =>
      path == null ? null : p.normalize(path);
}
