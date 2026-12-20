import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../app.dart';
import '../widgets/cover_art.dart';

/// Presets and per-band sliders. The bands come from the device's own
/// equalizer, so the frequencies are whatever the phone offers.
class EqualizerScreen extends StatefulWidget {
  const EqualizerScreen({super.key});

  @override
  State<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends State<EqualizerScreen> {
  List<double> _frequencies = const [];
  List<double> _gains = const [];
  bool _loading = true;

  static const presets = <String, List<double>>{
    'flat': [0, 0, 0, 0, 0],
    'bass': [7, 4, 0, -1, -2],
    'vocal': [-2, 0, 5, 3, 0],
    'podcast': [-3, 1, 5, 3, 1],
    'treble': [-2, -1, 0, 4, 6],
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final services = AppScope.of(context);
    final frequencies = await services.playback.equalizerBandFrequencies();
    final settings = services.store.settings;
    final gains = settings.equalizerGains.length == frequencies.length
        ? settings.equalizerGains
        : List<double>.filled(frequencies.length, 0);
    if (!mounted) return;
    setState(() {
      _frequencies = frequencies;
      _gains = gains;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final palette = context.palette;
    final types = context.types;
    final settings = services.store.settings;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(title: Text(context.tr('player.equalizer'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : !Platform.isAndroid
              ? EmptyState(
                  icon: Icons.equalizer_rounded,
                  title: context.tr('player.equalizer'),
                  body: 'The system equalizer is only available on Android.',
                )
              : ListView(
                  padding: EdgeInsets.fromLTRB(
                      context.layout.edge, 8, context.layout.edge, 40),
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: settings.equalizerEnabled,
                      onChanged: (value) async {
                        await services.store.updateSettings(
                          settings.copyWith(equalizerEnabled: value),
                        );
                        await services.playback.refreshEffects();
                      },
                      title: Text(context.tr('player.equalizer'),
                          style: types.body.copyWith(color: palette.onSurface)),
                      activeThumbColor: palette.accent,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entry in presets.entries)
                          AppChip(
                            label: entry.key,
                            selected: settings.equalizerPreset == entry.key,
                            onTap: () async {
                              final gains = _resample(entry.value, _frequencies.length);
                              setState(() => _gains = gains);
                              await services.store.updateSettings(settings.copyWith(
                                equalizerEnabled: true,
                                equalizerPreset: entry.key,
                                equalizerGains: gains,
                              ));
                              await services.playback
                                  .applyEqualizerPreset(entry.key, gains);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    for (var i = 0; i < _frequencies.length; i++)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _label(_frequencies[i]),
                                  style: types.secondary.copyWith(color: palette.onSurface),
                                ),
                              ),
                              Text(
                                '${_gains[i].toStringAsFixed(0)} dB',
                                style: types.caption.copyWith(color: palette.muted),
                              ),
                            ],
                          ),
                          Slider(
                            value: _gains[i].clamp(-12.0, 12.0),
                            min: -12,
                            max: 12,
                            divisions: 24,
                            onChanged: (value) {
                              final gains = List<double>.of(_gains);
                              gains[i] = value;
                              setState(() => _gains = gains);
                            },
                            onChangeEnd: (value) async {
                              await services.store.updateSettings(
                                settings.copyWith(
                                  equalizerEnabled: true,
                                  equalizerPreset: 'custom',
                                  equalizerGains: _gains,
                                ),
                              );
                              await services.playback
                                  .applyEqualizerPreset('custom', _gains);
                            },
                          ),
                        ],
                      ),
                  ],
                ),
    );
  }

  static List<double> _resample(List<double> preset, int count) {
    if (count <= 0) return preset;
    if (preset.length == count) return preset;
    return List<double>.generate(count, (i) {
      final position = i * (preset.length - 1) / (count - 1 == 0 ? 1 : count - 1);
      final low = position.floor().clamp(0, preset.length - 1);
      final high = position.ceil().clamp(0, preset.length - 1);
      final t = position - low;
      return preset[low] * (1 - t) + preset[high] * t;
    });
  }

  static String _label(double hz) {
    if (hz >= 1000) return '${(hz / 1000).toStringAsFixed(1)} kHz';
    return '${hz.toStringAsFixed(0)} Hz';
  }
}
