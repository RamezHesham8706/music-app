import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../models/models.dart';
import 'lyrics.dart';

/// Reads an .lrc file the user picked. Returns the raw text.
class FilePickerCompat {
  static Future<String?> pickLrc() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['lrc', 'txt'],
    );
    if (files.isEmpty) return null;
    final path = files.first.path;
    if (path == null) return null;
    try {
      return await File(path).readAsString();
    } catch (_) {
      return null;
    }
  }
}

/// Parses .lrc text into a document, or null when there is nothing usable.
LyricDoc? parseLrcFile(String raw, String trackId) {
  final doc = parseLrc(raw, trackId: trackId);
  if (doc.lines.isEmpty) return null;
  return doc;
}
