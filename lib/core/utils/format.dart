import 'package:intl/intl.dart';

/// Formats a duration as m:ss or h:mm:ss.
String fmtDuration(Duration d) {
  if (d.inSeconds <= 0) return '0:00';
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '$m:${s.toString().padLeft(2, '0')}';
}

String fmtMillis(int ms) => fmtDuration(Duration(milliseconds: ms));

/// Human readable byte size, e.g. "8.0 GB".
String fmtBytes(int bytes, {int decimals = 1}) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(decimals)} ${units[unit]}';
}

/// Short relative date for episode rows: Today, Yesterday, 12 Mar 2026.
String fmtRelativeDate(DateTime date, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final d = DateTime(date.year, date.month, date.day);
  final t = DateTime(today.year, today.month, today.day);
  final diff = t.difference(d).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return '${diff}d ago';
  if (date.year == today.year) return DateFormat.MMMd().format(date);
  return DateFormat.yMMMd().format(date);
}

/// Normalises text for search: lower case, Arabic diacritics and tatweel
/// removed, alef/ya/ta-marbuta folded so "احمد" finds "أحمد".
String normalizeForSearch(String input) {
  var s = input.toLowerCase();
  s = s.replaceAll(RegExp(r'[\u064B-\u0652\u0670\u0640]'), ''); // harakat, tatweel
  s = s.replaceAll('أ', 'ا').replaceAll('إ', 'ا').replaceAll('آ', 'ا');
  s = s.replaceAll('ى', 'ي').replaceAll('ئ', 'ي').replaceAll('ؤ', 'و');
  s = s.replaceAll('ة', 'ه');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return s;
}

/// "1 song" / "3 songs" without a full i18n plural system.
String pluralise(int n, String singular, String plural) =>
    '$n ${n == 1 ? singular : plural}';

/// File extension of a path or URL, lower case, without the dot.
String extensionOf(String pathOrUrl) {
  final clean = pathOrUrl.split('?').first.split('#').first;
  final dot = clean.lastIndexOf('.');
  if (dot == -1 || dot == clean.length - 1) return '';
  return clean.substring(dot + 1).toLowerCase();
}

const audioExtensions = <String>{
  'mp3',
  'm4a',
  'aac',
  'ogg',
  'oga',
  'opus',
  'flac',
  'wav',
  'mp4',
  'm4b',
};

bool looksLikeAudio(String pathOrUrl) =>
    audioExtensions.contains(extensionOf(pathOrUrl));

bool looksLikeStream(String pathOrUrl) =>
    pathOrUrl.toLowerCase().contains('.m3u8') ||
    pathOrUrl.toLowerCase().startsWith('http') && extensionOf(pathOrUrl) == '';
