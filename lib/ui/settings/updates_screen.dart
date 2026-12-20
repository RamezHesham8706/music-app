import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/update/update_service.dart';
import '../app.dart';
import '../widgets/cover_art.dart';

/// Check the release channel, download the build for this platform and hand it
/// to the installer.
class UpdatesScreen extends StatefulWidget {
  const UpdatesScreen({super.key});

  @override
  State<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends State<UpdatesScreen> {
  UpdateInfo? _info;
  String? _current;
  bool _checking = false;
  bool _downloading = false;
  double _progress = 0;
  String? _message;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final services = AppScope.of(context);
    setState(() {
      _checking = true;
      _message = null;
    });
    final current = await services.updates.currentVersion();
    final repo = services.store.settings.updateRepo;
    final info = await services.updates.check(repo);
    if (!mounted) return;
    setState(() {
      _current = current;
      _info = info != null && services.updates.isNewer(info.version, current)
          ? info
          : null;
      _checking = false;
      _message = repo.isEmpty
          ? context.tr('settings.updateRepoHint')
          : (info == null
              ? context.tr('settings.upToDate')
              : (services.updates.isNewer(info.version, current)
                  ? context
                      .tr('settings.updateAvailable')
                      .replaceAll('{v}', info.version)
                  : context.tr('settings.upToDate')));
    });
  }

  Future<void> _downloadAndInstall() async {
    final services = AppScope.of(context);
    final info = _info;
    if (info == null) return;
    setState(() {
      _downloading = true;
      _progress = 0;
    });
    final file = await services.updates.download(
      info,
      onProgress: (value) {
        if (mounted) setState(() => _progress = value);
      },
    );
    if (!mounted) return;
    if (file == null) {
      setState(() {
        _downloading = false;
        _message = context.tr('common.error');
      });
      return;
    }
    setState(() => _downloading = false);
    final ok = await services.updates.install(file);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _message = Platform.isAndroid
            ? 'Allow installs from this app, then try again.'
            : context.tr('common.error');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(title: Text(context.tr('settings.updates'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(context.layout.edge, 16, context.layout.edge, 40),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _current == null
                      ? ''
                      : context.tr('settings.version').replaceAll('{v}', _current!),
                  style: types.body.copyWith(color: palette.onSurface),
                ),
              ),
              TextButton(
                onPressed: _checking ? null : _check,
                child: Text(context.tr('settings.checkUpdates')),
              ),
            ],
          ),
          if (_checking) const LinearProgressIndicator(minHeight: 2),
          if (_message != null) ...[
            const SizedBox(height: 12),
            Text(_message!, style: types.body.copyWith(color: palette.muted)),
          ],
          if (_info != null) ...[
            const SizedBox(height: 16),
            if (_info!.notes.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(Rad.panel),
                ),
                child: Text(
                  _info!.notes,
                  style: types.secondary.copyWith(color: palette.muted),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _downloading ? null : _downloadAndInstall,
              icon: const Icon(Icons.system_update_rounded, size: 18),
              label: Text(context.tr('settings.updateNow')),
            ),
            if (_downloading) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: 3,
                  backgroundColor: palette.onSurface.withValues(alpha: 0.12),
                  valueColor: AlwaysStoppedAnimation(palette.accent),
                ),
              ),
            ],
          ],
          const SizedBox(height: 32),
          Text(
            Platform.isAndroid
                ? 'The APK is downloaded inside the app, then Android asks you to confirm the install. The new version installs over this one and keeps your library.'
                : 'The installer is downloaded, then the app closes so the new version can replace it.',
            style: types.caption.copyWith(color: palette.faint),
          ),
        ],
      ),
    );
  }
}
