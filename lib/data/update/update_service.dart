import 'dart:io';

import 'package:dio/dio.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class UpdateInfo {
  final String version;
  final String notes;
  final String? androidUrl;
  final String? windowsUrl;
  final String releaseUrl;
  final DateTime? publishedAt;

  const UpdateInfo({
    required this.version,
    this.notes = '',
    this.androidUrl,
    this.windowsUrl,
    this.releaseUrl = '',
    this.publishedAt,
  });
}

/// Checks a GitHub Releases channel, downloads the right artifact and hands it
/// to the platform installer.
///
/// The channel is the `owner/repository` string from settings, so the app can
/// be pointed at a release repository without any code change. Nothing is
/// uploaded from here: the app only reads releases that the user publishes.
class UpdateService {
  final Dio _dio;
  UpdateService({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 60),
              headers: const {
                'Accept': 'application/vnd.github+json',
                'User-Agent': 'MusicApp/1.0',
              },
              validateStatus: (code) => code != null && code < 500,
            ));

  Future<String> currentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return '1.0.0';
    }
  }

  /// Returns null when there is nothing newer (or the channel is not set).
  Future<UpdateInfo?> check(String repo) async {
    final cleaned = repo.trim();
    if (cleaned.isEmpty || !cleaned.contains('/')) return null;
    try {
      final response = await _dio.get<dynamic>(
        'https://api.github.com/repos/$cleaned/releases/latest',
      );
      if (response.statusCode != 200 || response.data is! Map) return null;
      final data = response.data as Map;
      final tag = (data['tag_name'] ?? '').toString();
      final version = _cleanVersion(tag);
      if (version.isEmpty) return null;
      final assets = (data['assets'] as List? ?? const []).whereType<Map>();
      String? apk;
      String? windows;
      for (final asset in assets) {
        final name = (asset['name'] ?? '').toString().toLowerCase();
        final url = (asset['browser_download_url'] ?? '').toString();
        if (url.isEmpty) continue;
        if (name.endsWith('.apk') && apk == null) apk = url;
        if ((name.endsWith('.exe') || name.endsWith('.msix') || name.endsWith('.zip')) &&
            windows == null) {
          windows = url;
        }
      }
      return UpdateInfo(
        version: version,
        notes: (data['body'] ?? '').toString(),
        androidUrl: apk,
        windowsUrl: windows,
        releaseUrl: (data['html_url'] ?? '').toString(),
        publishedAt: DateTime.tryParse((data['published_at'] ?? '').toString()),
      );
    } catch (_) {
      return null;
    }
  }

  bool isNewer(String candidate, String current) {
    final a = _parts(candidate);
    final b = _parts(current);
    for (var i = 0; i < 3; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av != bv) return av > bv;
    }
    return false;
  }

  Future<File?> download(UpdateInfo info, {void Function(double)? onProgress}) async {
    final isAndroid = Platform.isAndroid;
    final url = isAndroid ? info.androidUrl : info.windowsUrl;
    if (url == null) return null;
    final dir = await getTemporaryDirectory();
    final ext = isAndroid ? 'apk' : (url.toLowerCase().endsWith('.zip') ? 'zip' : 'exe');
    final file = File(p.join(dir.path, 'update-${info.version}.$ext'));
    if (await file.exists()) await file.delete();
    try {
      await _dio.download(
        url,
        file.path,
        onReceiveProgress: (received, total) {
          if (total > 0) onProgress?.call(received / total);
        },
      );
      return file;
    } catch (_) {
      return null;
    }
  }

  /// Opens the platform installer. Android shows its own confirm dialog;
  /// Windows runs the downloaded installer and the app closes so it can be
  /// replaced.
  Future<bool> install(File file) async {
    if (Platform.isAndroid) {
      final result = await OpenFilex.open(file.path);
      return result.type == ResultType.done;
    }
    if (Platform.isWindows) {
      await Process.start(file.path, const [], mode: ProcessStartMode.detached);
      exit(0);
    }
    return false;
  }

  static List<int> _parts(String version) => _cleanVersion(version)
      .split('.')
      .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
      .toList();

  static String _cleanVersion(String tag) =>
      tag.trim().replaceAll(RegExp(r'^[vV]'), '').split('+').first;
}
