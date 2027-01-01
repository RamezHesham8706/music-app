/// Guesses the tags a downloaded file usually carries badly or not at all.
///
/// Downloaded music often arrives as `01 - Artist - Title (Official Video).mp3`
/// inside a folder named after the album. Tags are frequently missing, wrong,
/// or only hold the file name. These helpers turn the path into something the
/// library can sort, search and group.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

/// Tags read from the file name and the folders around it.
class GuessedTags {
  final String title;
  final String artist;
  final String album;
  final int trackNumber;
  final int discNumber;
  final int year;

  const GuessedTags({
    this.title = '',
    this.artist = '',
    this.album = '',
    this.trackNumber = 0,
    this.discNumber = 0,
    this.year = 0,
  });
}

/// Parent folder names that say nothing about the music itself.
const _genericFolders = {
  'music',
  'musics',
  'downloads',
  'download',
  'audio',
  'songs',
  'song',
  'música',
  'musica',
  'موسيقى',
  'أغاني',
  'اغاني',
  'تحميل',
  'تنزيل',
  'sdcard',
  'storage',
  'emulated',
  '0',
  'new folder',
  'unknown artist',
  'unknown album',
};

/// Words inside brackets that describe the upload, not the song.
const _noiseWords = [
  'official',
  'lyrics',
  'lyric',
  'audio',
  'video',
  'hd',
  'hq',
  '4k',
  'm/v',
  'music video',
  'visualizer',
  'remaster',
  'remastered',
  'explicit',
  'clean',
  '320',
  '128',
  '256',
  'kbps',
  'flac',
  'mp3',
  'm4a',
  'wav',
  'prod',
  'prod.',
  'by',
  'clip',
  'клип',
  'كلمات',
  'فيديو',
  'أوديو',
  'جودة',
  'نسخة',
];

/// Reads the whole path and returns the best tags it can infer.
GuessedTags guessFromPath(String filePath) {
  final file = p.basenameWithoutExtension(filePath);
  final parent = p.basename(p.dirname(filePath));
  final grandParent = p.basename(p.dirname(p.dirname(filePath)));

  var name = file.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  // A leading track number: "01 ", "01. ", "01 - ", "1-", "01_".
  var trackNumber = 0;
  final leading = RegExp(r'^(\d{1,3})\s*[-._)]?\s+').firstMatch(name);
  if (leading != null) {
    trackNumber = int.tryParse(leading.group(1)!) ?? 0;
    name = name.substring(leading.end).trim();
  }

  name = stripNoise(name);

  var artist = '';
  var album = '';
  var title = name;

  final parts = name.split(RegExp(r'\s+[-–—]\s+'));
  if (parts.length >= 3) {
    artist = parts.first.trim();
    album = parts[1].trim();
    title = parts.sublist(2).join(' - ').trim();
  } else if (parts.length == 2) {
    artist = parts.first.trim();
    title = parts[1].trim();
  }

  // Fall back to the folders for artist and album.
  final folderAlbum = cleanFolderName(parent);
  final folderArtist = cleanFolderName(grandParent);
  if (album.isEmpty && folderAlbum.isNotEmpty) album = folderAlbum;
  if (artist.isEmpty && _isArtistFolder(folderArtist)) artist = folderArtist;

  var year = _yearFrom(parent);
  if (year == 0) year = _yearFrom(file);

  if (title.isEmpty) title = name;
  return GuessedTags(
    title: title.trim(),
    artist: artist.trim(),
    album: album.trim(),
    trackNumber: trackNumber,
    year: year,
  );
}

/// Removes upload noise: "(Official Video)", "[HD]", "320kbps", trailing dashes.
String stripNoise(String input) {
  var out = input;

  // Bracket groups that talk about the upload.
  out = out.replaceAllMapped(RegExp(r'[\(\[\{]([^\)\]\}]*)[\)\]\}]'), (m) {
    final inner = m.group(1)!.toLowerCase();
    final isNoise = _noiseWords.any((w) => inner.contains(w));
    return isNoise ? ' ' : m.group(0)!;
  });

  // Bare noise words at the end: "Song 320kbps", "Song HD".
  out = out.replaceAll(RegExp(r'\b\d{2,3}\s?kbps\b', caseSensitive: false), ' ');
  out = out.replaceAll(RegExp(r'\b(official\s+(music\s+)?video|official\s+audio|lyrics?\s+video)\b',
          caseSensitive: false),
      ' ');

  // Dangling separators left behind by the removals.
  out = out.replaceAll(RegExp(r'[\s\-–—_]+$'), '');
  out = out.replaceAll(RegExp(r'^[\s\-–—_]+'), '');
  out = out.replaceAll(RegExp(r'\s{2,}'), ' ');
  return out.trim();
}

/// A folder name without the year, the format and the noise.
String cleanFolderName(String folder) {
  if (folder.isEmpty || _genericFolders.contains(folder.toLowerCase())) return '';
  var out = folder.replaceAll('_', ' ');
  out = out.replaceAll(RegExp(r'[\(\[\{]\s*(19|20)\d{2}\s*[\)\]\}]'), ' ');
  out = out.replaceAll(RegExp(r'\b(19|20)\d{2}\b'), ' ');
  out = stripNoise(out);
  out = out.replaceAll(RegExp(r'\s{2,}'), ' ');
  return out.trim();
}

bool _isArtistFolder(String folder) {
  if (folder.isEmpty) return false;
  if (_genericFolders.contains(folder.toLowerCase())) return false;
  // A folder that looks like a catalogue number or a single word genre is a
  // weak artist signal, but better than nothing.
  return !RegExp(r'^\d+$').hasMatch(folder);
}

int _yearFrom(String text) {
  final m = RegExp(r'\b(19[5-9]\d|20[0-4]\d)\b').firstMatch(text);
  return m == null ? 0 : int.tryParse(m.group(1)!) ?? 0;
}

/// Picks a cover image that sits next to the audio file, if any.
///
/// Downloads usually ship `cover.jpg` or `folder.jpg` beside the tracks, and a
/// whole album folder shares one image. Returns null when there is nothing.
String? findSidecarCover(String audioPath) {
  const names = [
    'cover',
    'folder',
    'front',
    'album',
    'albumart',
    'albumartsmall',
    'artwork',
    'art',
  ];
  const extensions = ['.jpg', '.jpeg', '.png', '.webp'];

  final dir = Directory(p.dirname(audioPath));
  if (!dir.existsSync()) return null;
  try {
    for (final entry in dir.listSync(followLinks: false)) {
      if (entry is! File) continue;
      final base = p.basenameWithoutExtension(entry.path).toLowerCase();
      final ext = p.extension(entry.path).toLowerCase();
      if (!extensions.contains(ext)) continue;
      if (names.contains(base)) return entry.path;
    }
  } catch (_) {
    return null;
  }
  return null;
}
