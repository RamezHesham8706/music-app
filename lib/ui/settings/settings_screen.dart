import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/format.dart';
import '../../data/models/models.dart';
import '../app.dart';
import 'equalizer_screen.dart';
import 'storage_screen.dart';
import 'updates_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final store = services.store;
    final palette = context.palette;
    final types = context.types;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final settings = store.settings;
        return Scaffold(
          backgroundColor: palette.background,
          appBar: AppBar(title: Text(context.tr('settings.title'))),
          body: ListView(
            padding: EdgeInsets.fromLTRB(context.layout.edge, 8, context.layout.edge, 40),
            children: [
              _SectionTitle(context.tr('settings.language')),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(context.tr('settings.english')),
                    selected: settings.language == 'en',
                    onSelected: (_) =>
                        store.updateSettings(settings.copyWith(language: 'en')),
                  ),
                  ChoiceChip(
                    label: Text(context.tr('settings.arabic')),
                    selected: settings.language == 'ar',
                    onSelected: (_) =>
                        store.updateSettings(settings.copyWith(language: 'ar')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                context.tr('settings.followCover'),
                style: types.body.copyWith(color: palette.onSurface),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.followCoverPalette,
                onChanged: (value) =>
                    store.updateSettings(settings.copyWith(followCoverPalette: value)),
                title: Text(
                  context.tr('settings.appearance'),
                  style: types.caption.copyWith(color: palette.muted),
                ),
                activeThumbColor: palette.accent,
              ),
              _SectionTitle(context.tr('settings.audio')),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.equalizer_rounded),
                title: Text(context.tr('player.equalizer'),
                    style: types.body.copyWith(color: palette.onSurface)),
                subtitle: Text(
                  Platform.isAndroid ? settings.equalizerPreset : 'Android only',
                  style: types.caption.copyWith(color: palette.muted),
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const EqualizerScreen()),
                ),
              ),
              _SliderTile(
                label: context.tr('player.boost'),
                value: settings.boostDb,
                max: 10,
                divisions: 10,
                suffix: '${settings.boostDb.toStringAsFixed(0)} dB',
                onChanged: (value) async {
                  await store.updateSettings(settings.copyWith(boostDb: value));
                  await services.playback.refreshEffects();
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.normalizeLoudness,
                onChanged: (value) =>
                    store.updateSettings(settings.copyWith(normalizeLoudness: value)),
                title: Text(context.tr('player.normalize'),
                    style: types.body.copyWith(color: palette.onSurface)),
                activeThumbColor: palette.accent,
              ),
              _SliderTile(
                label: context.tr('settings.defaultSpeed'),
                value: settings.defaultSpeed,
                min: 0.5,
                max: 3.0,
                divisions: 10,
                suffix: '${settings.defaultSpeed.toStringAsFixed(1)}x',
                onChanged: (value) async {
                  await store.updateSettings(settings.copyWith(defaultSpeed: value));
                  await services.playback.setSpeed(value);
                },
              ),
              _SectionTitle(context.tr('settings.downloads')),
              _QualityTile(
                label: context.tr('settings.wifiQuality'),
                value: settings.wifiQuality,
                onChanged: (quality) =>
                    store.updateSettings(settings.copyWith(wifiQuality: quality)),
              ),
              _QualityTile(
                label: context.tr('settings.mobileQuality'),
                value: settings.mobileQuality,
                onChanged: (quality) =>
                    store.updateSettings(settings.copyWith(mobileQuality: quality)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.dataSaver,
                onChanged: (value) =>
                    store.updateSettings(settings.copyWith(dataSaver: value)),
                title: Text(context.tr('settings.dataSaver'),
                    style: types.body.copyWith(color: palette.onSurface)),
                subtitle: Text(
                  context.tr('settings.dataSaverBody'),
                  style: types.caption.copyWith(color: palette.muted),
                ),
                activeThumbColor: palette.accent,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.autoDownloadWifi,
                onChanged: (value) =>
                    store.updateSettings(settings.copyWith(autoDownloadWifi: value)),
                title: Text(context.tr('pod.autoDownload'),
                    style: types.body.copyWith(color: palette.onSurface)),
                activeThumbColor: palette.accent,
              ),
              _SectionTitle(context.tr('settings.cache')),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('settings.cacheLimit'),
                    style: types.body.copyWith(color: palette.onSurface)),
                trailing: DropdownButton<int>(
                  value: settings.cacheLimitBytes,
                  dropdownColor: palette.surfaceHigh,
                  underline: const SizedBox.shrink(),
                  items: const [
                    (4 * 1024 * 1024 * 1024, '4 GB'),
                    (8 * 1024 * 1024 * 1024, '8 GB'),
                    (16 * 1024 * 1024 * 1024, '16 GB'),
                    (32 * 1024 * 1024 * 1024, '32 GB'),
                    (0, '∞'),
                  ]
                      .map((entry) => DropdownMenuItem<int>(
                            value: entry.$1,
                            child: Text(entry.$2, style: types.body),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value == null) return;
                    store.updateSettings(settings.copyWith(cacheLimitBytes: value));
                  },
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('settings.cacheUsed'),
                    style: types.body.copyWith(color: palette.onSurface)),
                subtitle: Text(
                  fmtBytes(store.cacheBytes),
                  style: types.caption.copyWith(color: palette.muted),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const StorageScreen()),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('settings.clearCache'),
                    style: types.body.copyWith(color: palette.onSurface)),
                onTap: () async {
                  final freed = await services.cache.clearAll();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(fmtBytes(freed))),
                    );
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('settings.clearOld'),
                    style: types.body.copyWith(color: palette.onSurface)),
                onTap: () async {
                  final freed = await services.cache.clearOld();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(fmtBytes(freed))),
                    );
                  }
                },
              ),
              _SectionTitle(context.tr('settings.notifications')),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: settings.newEpisodeAlerts,
                onChanged: (value) async {
                  await store.updateSettings(settings.copyWith(newEpisodeAlerts: value));
                  if (value && Platform.isAndroid) {
                    await Permission.notification.request();
                  }
                },
                title: Text(context.tr('settings.newEpisodeAlerts'),
                    style: types.body.copyWith(color: palette.onSurface)),
                activeThumbColor: palette.accent,
              ),
              if (Platform.isAndroid) ...[
                _SectionTitle(context.tr('settings.battery')),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('settings.batteryBody'),
                      style: types.caption.copyWith(color: palette.muted)),
                  trailing: TextButton(
                    onPressed: () => Permission.ignoreBatteryOptimizations.request(),
                    child: Text(context.tr('settings.openBattery')),
                  ),
                ),
              ],
              _SectionTitle(context.tr('settings.updates')),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('settings.updateRepo'),
                    style: types.body.copyWith(color: palette.onSurface)),
                subtitle: Text(
                  settings.updateRepo.isEmpty
                      ? context.tr('settings.updateRepoHint')
                      : settings.updateRepo,
                  style: types.caption.copyWith(color: palette.muted),
                ),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: () => _editRepo(context),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('settings.checkUpdates'),
                    style: types.body.copyWith(color: palette.onSurface)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const UpdatesScreen()),
                ),
              ),
              FutureBuilder<String>(
                future: PackageInfo.fromPlatform().then((i) => i.version).catchError(
                      (_) => '1.0.0',
                    ),
                builder: (context, snapshot) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    context
                        .tr('settings.version')
                        .replaceAll('{v}', snapshot.data ?? '1.0.0'),
                    style: types.caption.copyWith(color: palette.faint),
                  ),
                ),
              ),
              _SectionTitle(context.tr('settings.about')),
              Text(
                context.tr('settings.aboutBody'),
                style: types.caption.copyWith(color: palette.muted),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editRepo(BuildContext context) async {
    final services = AppScope.of(context);
    final controller =
        TextEditingController(text: services.store.settings.updateRepo);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('settings.updateRepo')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: context.tr('settings.updateRepoHint'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.tr('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: Text(context.tr('common.save')),
          ),
        ],
      ),
    );
    if (result != null) {
      await services.store
          .updateSettings(services.store.settings.copyWith(updateRepo: result));
    }
  }
}

class _SectionTitle extends StatelessWidget {
  final String label;
  const _SectionTitle(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(
        label,
        style: context.types.caption.copyWith(
          color: context.palette.faint,
          letterSpacing: 0.8,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SliderTile extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String suffix;
  final ValueChanged<double> onChanged;

  const _SliderTile({
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions = 10,
    this.suffix = '',
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label, style: types.body.copyWith(color: palette.onSurface)),
            ),
            Text(suffix, style: types.caption.copyWith(color: palette.muted)),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _QualityTile extends StatelessWidget {
  final String label;
  final AudioQuality value;
  final ValueChanged<AudioQuality> onChanged;

  const _QualityTile({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final types = context.types;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: types.body.copyWith(color: palette.onSurface)),
      trailing: DropdownButton<AudioQuality>(
        value: value,
        dropdownColor: palette.surfaceHigh,
        underline: const SizedBox.shrink(),
        items: AudioQuality.values
            .map((q) => DropdownMenuItem<AudioQuality>(
                  value: q,
                  child: Text(q.name, style: types.body),
                ))
            .toList(),
        onChanged: (q) {
          if (q != null) onChanged(q);
        },
      ),
    );
  }
}
