import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/format.dart';
import '../models/models.dart';
import 'tag_guesser.dart';
import '../store/app_store.dart';

class ImportReport {
  final int added;
  final int skipped;
  final int failed;
  const ImportReport({this.added = 0, this.skipped = 0, this.failed = 0});

  ImportReport operator +(ImportReport other) => ImportReport(
        added: added + other.added,
        skipped: skipped + other.skipped,
        failed: failed + other.failed,
      );

  bool get isEmpty => added == 0 && skipped == 0 && failed == 0;
}

/// Turns files on the device into library tracks.
///
/// Files are read in place: nothing is copied, so the library stays small and
/// the originals keep their own folder structure.
class LocalImporter {
  final AppStore store;
  LocalImporter(this.store);

  /// Multi-select through the system picker.
  Future<ImportReport> pickFiles() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.audio,
      dialogTitle: 'Select audio files',
    );
    final paths = picked.map((f) => f.path).whereType<String>().toList();
    if (paths.isEmpty) return const ImportReport();
    return importPaths(paths);
  }

  /// A folder, scanned recursively.
  Future<ImportReport> pickFolder() async {
    final uri = await FilePicker.pickDirectory(dialogTitle: 'Choose a music folder');
    if (uri == null) return const ImportReport();
    if (uri.scheme != 'file') return const ImportReport(failed: 1);
    return importPaths([uri.toFilePath()]);
  }

  /// Scans the usual music locations on the device. On Android this is what
  /// finds files the user already has without copying anything.
  Future<ImportReport> scanDevice() async {
    final candidates = <String>[];
    if (Platform.isAndroid) {
      const roots = [
        '/storage/emulated/0/Music',
        '/storage/emulated/0/Download',
        '/storage/emulated/0/Documents',
        '/storage/emulated/0/Audio',
        '/sdcard/Music',
      ];
      for (final r in roots) {
        if (await Directory(r).exists()) candidates.add(r);
      }
    } else {
      final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
      if (home != null) {
        for (final sub in ['Music', 'Downloads']) {
          final dir = p.join(home, sub);
          if (await Directory(dir).exists()) candidates.add(dir);
        }
      }
    }
    if (candidates.isEmpty) return const ImportReport();
    return importPaths(candidates);
  }

  /// Imports files and folders. Duplicates (same absolute path) are skipped.
  Future<ImportReport> importPaths(List<String> paths) async {
    var report = const ImportReport();
    final existing = {for (final t in store.tracks) t.uri};
    final found = <File>[];

    for (final path in paths) {
      final type = FileSystemEntity.typeSync(path);
      if (type == FileSystemEntityType.directory) {
        try {
          await for (final entity in Directory(path).list(recursive: true, followLinks: false)) {
            if (entity is File && looksLikeAudio(entity.path)) found.add(entity);
          }
        } catch (_) {
          report += const ImportReport(failed: 1);
        }
      } else if (type == FileSystemEntityType.file && looksLikeAudio(path)) {
        found.add(File(path));
      }
    }

    final tracks = <Track>[];
    for (final file in found) {
      if (existing.contains(file.path)) {
        report += const ImportReport(skipped: 1);
        continue;
      }
      try {
        tracks.add(await trackFromFile(file));
        existing.add(file.path);
      } catch (_) {
        report += const ImportReport(failed: 1);
      }
    }

    if (tracks.isNotEmpty) {
      await store.upsertTracks(tracks);
      report += ImportReport(added: tracks.length);
    }
    return report;
  }

  /// Reads tags and cover art for one file. Falls back to the file name when
  /// the file has no tags, which is common for downloaded music.
  Future<Track> trackFromFile(File file) async {
    final id = 'tr_${sha1.convert(file.path.codeUnits).toString().substring(0, 16)}';
    AudioMetadata? meta;
    try {
      meta = readMetadata(file, getImage: true);
    } catch (_) {
      meta = null;
    }

    final guess = guessFromPath(file.path);

    // Tags win when they exist, but downloaded files often carry the upload
    // noise in them too ("Song (Official Video)"), so both go through the same
    // clean-up and the path fills whatever the tags left empty.
    var title = stripNoise(meta?.title?.trim() ?? '');
    if (title.isEmpty || title.toLowerCase() == p.basenameWithoutExtension(file.path).toLowerCase()) {
      title = guess.title;
    }
    if (title.isEmpty) title = p.basenameWithoutExtension(file.path);

    var artist = stripNoise(meta?.artist?.trim() ?? '');
    if (artist.isEmpty) artist = guess.artist;
    var album = cleanFolderName(meta?.album?.trim() ?? '');
    if (album.isEmpty) album = guess.album;

    final trackNumber = (meta?.trackNumber ?? 0) > 0 ? meta!.trackNumber! : guess.trackNumber;
    final discNumber = (meta?.discNumber ?? 0) > 0 ? meta!.discNumber! : guess.discNumber;
    final year = (meta?.year?.year ?? 0) > 0 ? meta!.year!.year : guess.year;
    final size = await file.length();

    String? artPath;
    final pictures = meta?.pictures ?? const <Picture>[];
    if (pictures.isEmpty) {
      // Nothing embedded: use the cover that sits beside the file, then the one
      // already known for this album.
      artPath = findSidecarCover(file.path);
    }
    if (pictures.isNotEmpty) {
      try {
        final dir = Directory(p.join(store.cacheDir.path, 'art'));
        await dir.create(recursive: true);
        final ext = pictures.first.mimetype.contains('png') ? 'png' : 'jpg';
        final out = File(p.join(dir.path, '$id.$ext'));
        await out.writeAsBytes(pictures.first.bytes, flush: true);
        artPath = out.path;
      } catch (_) {}
    }

    final albumId = album.isEmpty ? '' : normalizeForSearch('$album|$artist');
    if (artPath == null && albumId.isNotEmpty) {
      for (final known in store.tracks) {
        if (known.albumId == albumId && known.artPath != null) {
          artPath = known.artPath;
          break;
        }
      }
    }

    return Track(
      id: id,
      title: title,
      artist: artist,
      album: album,
      albumId: albumId,
      uri: file.path,
      source: TrackSource.local,
      durationMs: meta?.duration?.inMilliseconds ?? 0,
      artPath: artPath,
      trackNumber: trackNumber,
      discNumber: discNumber,
      year: year,
      addedAt: DateTime.now(),
      sizeBytes: size,
    );
  }

  /// Imports an .m3u/.m3u8 playlist file: one path or URL per line.
  Future<ImportReport> importPlaylistFile() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['m3u', 'm3u8', 'csv', 'txt'],
    );
    if (picked.isEmpty) return const ImportReport();
    final path = picked.first.path;
    if (path == null) return const ImportReport(failed: 1);
    final lines = await File(path).readAsLines();
    final base = p.dirname(path);
    final localPaths = <String>[];
    for (var line in lines) {
      line = line.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final parts = line.split(',');
      final candidate = parts.first.trim();
      if (candidate.startsWith('http')) continue; // handled as a link
      localPaths.add(p.isAbsolute(candidate) ? candidate : p.join(base, candidate));
    }
    return importPaths(localPaths);
  }
}
