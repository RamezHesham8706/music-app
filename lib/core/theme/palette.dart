import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// OKLCH colour: perceptual lightness 0..1, chroma, hue in degrees.
class Oklch {
  final double l;
  final double c;
  final double h;
  const Oklch(this.l, this.c, this.h);

  Oklch withValues({double? l, double? c, double? h}) =>
      Oklch(l ?? this.l, c ?? this.c, h ?? this.h);

  @override
  String toString() =>
      'Oklch(${l.toStringAsFixed(3)}, ${c.toStringAsFixed(3)}, ${h.toStringAsFixed(1)})';
}

double _srgbToLinear(double v) =>
    v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();

double _linearToSrgb(double v) {
  final c = v <= 0.0031308 ? 12.92 * v : 1.055 * math.pow(v, 1 / 2.4) - 0.055;
  return c.clamp(0.0, 1.0);
}

/// sRGB -> OKLCH (Björn Ottosson's OKLab).
Oklch rgbToOklch(Color color) {
  final r = _srgbToLinear(color.r);
  final g = _srgbToLinear(color.g);
  final b = _srgbToLinear(color.b);

  final l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b;
  final m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b;
  final s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b;

  final l_ = _cbrt(l);
  final m_ = _cbrt(m);
  final s_ = _cbrt(s);

  final okL = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_;
  final okA = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_;
  final okB = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_;

  final chroma = math.sqrt(okA * okA + okB * okB);
  var hue = math.atan2(okB, okA) * 180 / math.pi;
  if (hue < 0) hue += 360;
  return Oklch(okL, chroma, hue);
}

/// OKLCH -> sRGB, clamped into gamut.
Color oklchToColor(Oklch v) {
  final hueRad = v.h * math.pi / 180;
  final a = v.c * math.cos(hueRad);
  final b = v.c * math.sin(hueRad);

  final l_ = v.l + 0.3963377774 * a + 0.2158037573 * b;
  final m_ = v.l - 0.1055613458 * a - 0.0638541728 * b;
  final s_ = v.l - 0.0894841775 * a - 1.2914855480 * b;

  final l = l_ * l_ * l_;
  final m = m_ * m_ * m_;
  final s = s_ * s_ * s_;

  final r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s;
  final g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s;
  final bb = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s;

  return Color.fromARGB(
    255,
    (_linearToSrgb(r) * 255).round().clamp(0, 255),
    (_linearToSrgb(g) * 255).round().clamp(0, 255),
    (_linearToSrgb(bb) * 255).round().clamp(0, 255),
  );
}

double _cbrt(double v) => v < 0 ? -math.pow(-v, 1 / 3).toDouble() : math.pow(v, 1 / 3).toDouble();

/// WCAG relative luminance and contrast ratio.
double relativeLuminance(Color color) =>
    0.2126 * _srgbToLinear(color.r) +
    0.7152 * _srgbToLinear(color.g) +
    0.0722 * _srgbToLinear(color.b);

double contrastRatio(Color a, Color b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// Shortest hue path between two hues, in degrees.
double hueDelta(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

Oklch _lerpOklch(Oklch a, Oklch b, double t) {
  var dh = (b.h - a.h) % 360;
  if (dh > 180) dh -= 360;
  if (dh < -180) dh += 360;
  var h = a.h + dh * t;
  if (h < 0) h += 360;
  if (h >= 360) h -= 360;
  return Oklch(
    a.l + (b.l - a.l) * t,
    a.c + (b.c - a.c) * t,
    h,
  );
}

/// One colour cluster found in the cover art.
class CoverCluster {
  final Oklch color;
  final double weight; // share of pixels, 0..1
  const CoverCluster(this.color, this.weight);
}

/// The app's live colour set. Background is the cover's dominant hue pushed
/// dark, accent is the second colour lifted, text is chosen for contrast.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Color background;
  final Color surface;
  final Color surfaceHigh;
  final Color accent;
  final Color onSurface;
  final Color onAccent;
  final Color primary;
  final bool isDark;

  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.accent,
    required this.onSurface,
    required this.onAccent,
    required this.primary,
    required this.isDark,
  });

  /// Used before any cover art is known, and if a cover yields nothing usable.
  static const AppPalette fallback = AppPalette(
    background: Color(0xFF240205),
    surface: Color(0xFF2E0508),
    surfaceHigh: Color(0xFF3A0A0D),
    accent: Color(0xFFD3A32D),
    onSurface: Color(0xFFF6F0EA),
    onAccent: Color(0xFF1A1200),
    primary: Color(0xFF8E2A32),
    isDark: true,
  );

  Color get muted => onSurface.withValues(alpha: 0.62);
  Color get faint => onSurface.withValues(alpha: 0.38);
  Color get hairline => onSurface.withValues(alpha: 0.10);

  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceHigh,
    Color? accent,
    Color? onSurface,
    Color? onAccent,
    Color? primary,
    bool? isDark,
  }) =>
      AppPalette(
        background: background ?? this.background,
        surface: surface ?? this.surface,
        surfaceHigh: surfaceHigh ?? this.surfaceHigh,
        accent: accent ?? this.accent,
        onSurface: onSurface ?? this.onSurface,
        onAccent: onAccent ?? this.onAccent,
        primary: primary ?? this.primary,
        isDark: isDark ?? this.isDark,
      );

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }

  /// Addendum section 8: the background moves with the cover immediately,
  /// text follows 80ms later. [t] is the 0..1 progress of the 680ms window.
  static AppPalette lerpStaggered(AppPalette a, AppPalette b, double t) {
    final tBg = (t / 0.88).clamp(0.0, 1.0);
    final tFg = ((t - 0.12) / 0.88).clamp(0.0, 1.0);
    return AppPalette(
      background: Color.lerp(a.background, b.background, tBg)!,
      surface: Color.lerp(a.surface, b.surface, tBg)!,
      surfaceHigh: Color.lerp(a.surfaceHigh, b.surfaceHigh, tBg)!,
      primary: Color.lerp(a.primary, b.primary, tBg)!,
      accent: Color.lerp(a.accent, b.accent, tFg)!,
      onSurface: Color.lerp(a.onSurface, b.onSurface, tFg)!,
      onAccent: Color.lerp(a.onAccent, b.onAccent, tFg)!,
      isDark: t < 0.5 ? a.isDark : b.isDark,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppPalette &&
      other.background == background &&
      other.surface == surface &&
      other.surfaceHigh == surfaceHigh &&
      other.accent == accent &&
      other.onSurface == onSurface &&
      other.onAccent == onAccent &&
      other.primary == primary &&
      other.isDark == isDark;

  @override
  int get hashCode => Object.hash(
        background,
        surface,
        surfaceHigh,
        accent,
        onSurface,
        onAccent,
        primary,
        isDark,
      );
}

/// Turns cover art into a palette using the addendum's rules (section 7).
class PaletteEngine {
  const PaletteEngine._();

  static Future<AppPalette> fromImageBytes(Uint8List bytes, {int k = 6}) async {
    try {
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 64,
        targetHeight: 64,
      );
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      frame.image.dispose();
      if (data == null) return AppPalette.fallback;
      final clusters = kmeans(data.buffer.asUint8List(), k);
      return fromClusters(clusters);
    } catch (_) {
      return AppPalette.fallback;
    }
  }

  /// Deterministic k-means (k=6, 12 iterations) over a 64x64 downsample.
  static List<CoverCluster> kmeans(Uint8List rgba, int k, {int iterations = 12}) {
    final n = rgba.length ~/ 4;
    if (n == 0) return const [];
    final labs = Float32List(n * 3);
    var valid = 0;
    for (var i = 0; i < n; i++) {
      final alpha = rgba[i * 4 + 3];
      if (alpha < 200) continue;
      final color = Color.fromARGB(
        255,
        rgba[i * 4],
        rgba[i * 4 + 1],
        rgba[i * 4 + 2],
      );
      final ok = rgbToOklch(color);
      final hueRad = ok.h * math.pi / 180;
      labs[valid * 3] = ok.l;
      labs[valid * 3 + 1] = ok.c * math.cos(hueRad);
      labs[valid * 3 + 2] = ok.c * math.sin(hueRad);
      valid++;
    }
    if (valid == 0) return const [];

    final rng = math.Random(7);
    // k-means++ seeding, deterministic.
    final centers = <List<double>>[];
    centers.add([labs[0], labs[1], labs[2]]);
    while (centers.length < k) {
      var best = 0;
      var bestDist = -1.0;
      for (var i = 0; i < valid; i++) {
        var minD = double.infinity;
        for (final c in centers) {
          final d = _dist2(labs, i, c);
          if (d < minD) minD = d;
        }
        if (minD > bestDist) {
          bestDist = minD;
          best = i;
        }
      }
      if (bestDist <= 0) break;
      centers.add([labs[best * 3], labs[best * 3 + 1], labs[best * 3 + 2]]);
      // jitter keeps seeding from collapsing on flat covers
      if (rng.nextDouble() < 0) break;
    }

    final counts = List<int>.filled(centers.length, 0);
    for (var iter = 0; iter < iterations; iter++) {
      final sums = List<List<double>>.generate(
        centers.length,
        (_) => [0.0, 0.0, 0.0],
      );
      counts.fillRange(0, counts.length, 0);
      for (var i = 0; i < valid; i++) {
        var best = 0;
        var bestD = double.infinity;
        for (var c = 0; c < centers.length; c++) {
          final d = _dist2(labs, i, centers[c]);
          if (d < bestD) {
            bestD = d;
            best = c;
          }
        }
        counts[best]++;
        sums[best][0] += labs[i * 3];
        sums[best][1] += labs[i * 3 + 1];
        sums[best][2] += labs[i * 3 + 2];
      }
      for (var c = 0; c < centers.length; c++) {
        if (counts[c] == 0) continue;
        centers[c] = [
          sums[c][0] / counts[c],
          sums[c][1] / counts[c],
          sums[c][2] / counts[c],
        ];
      }
    }

    final out = <CoverCluster>[];
    for (var c = 0; c < centers.length; c++) {
      if (counts[c] == 0) continue;
      final a = centers[c][1];
      final b = centers[c][2];
      var hue = math.atan2(b, a) * 180 / math.pi;
      if (hue < 0) hue += 360;
      out.add(CoverCluster(
        Oklch(centers[c][0], math.sqrt(a * a + b * b), hue),
        counts[c] / valid,
      ));
    }
    out.sort((x, y) => y.weight.compareTo(x.weight));
    return out;
  }

  static double _dist2(Float32List labs, int i, List<double> c) {
    final dl = labs[i * 3] - c[0];
    final da = labs[i * 3 + 1] - c[1];
    final db = labs[i * 3 + 2] - c[2];
    return dl * dl + da * da + db * db;
  }

  /// Addendum section 7 rules 1-7.
  static AppPalette fromClusters(List<CoverCluster> clusters) {
    if (clusters.isEmpty) return AppPalette.fallback;

    // Rule 1: ignore near-neutral, near-white and near-black clusters.
    final eligible = clusters
        .where((c) =>
            c.color.c >= 0.03 && c.color.l > 0.08 && c.color.l < 0.95)
        .toList();

    if (eligible.isEmpty) return AppPalette.fallback;

    // Rule 2: dominant = biggest area.
    final dominant = eligible.first;

    // Rule 3: second colour wins on a contrast score, needing either a hue
    // step or a big lightness step, and enough chroma to read as a colour.
    CoverCluster? second;
    var bestScore = -1.0;
    for (final c in eligible.skip(1)) {
      if (c.color.c < 0.05) continue;
      final dh = hueDelta(c.color.h, dominant.color.h);
      final dl = (c.color.l - dominant.color.l).abs();
      if (dh > 40 && dl < 0.30) continue;
      final score = 0.65 * (dh / 180) + 0.35 * (dl / 0.5);
      if (score > bestScore) {
        bestScore = score;
        second = c;
      }
    }

    // Rule 4: a single usable colour keeps its hue at lightness 0.76.
    final accentBase = second != null
        ? second.color
        : Oklch(0.76, math.max(dominant.color.c, 0.06), dominant.color.h);

    // Rule 5: background = dominant hue, darkened, chroma reduced.
    final bg = Oklch(
      (dominant.color.l * 0.42).clamp(0.06, 0.14),
      (dominant.color.c * 0.55).clamp(0.0, 0.10),
      dominant.color.h,
    );

    // Rule 6: accent lifted into 0.72..0.80 with 0.06..0.14 chroma.
    final accent = Oklch(
      accentBase.l.clamp(0.72, 0.80),
      accentBase.c.clamp(0.06, 0.14),
      accentBase.h,
    );

    final background = oklchToColor(bg);
    final surface = oklchToColor(bg.withValues(l: (bg.l + 0.035).clamp(0.0, 1.0)));
    final surfaceHigh = oklchToColor(bg.withValues(l: (bg.l + 0.07).clamp(0.0, 1.0)));
    final accentColor = oklchToColor(accent);

    // Rule 7: text colour by contrast (WCAG AA at 4.5:1).
    final lightText = const Color(0xFFF7F3EF);
    final darkText = const Color(0xFF14100E);
    final onSurface = contrastRatio(background, lightText) >= 4.5
        ? lightText
        : darkText;
    final onAccent = contrastRatio(accentColor, darkText) >=
            contrastRatio(accentColor, lightText)
        ? darkText
        : lightText;

    return AppPalette(
      background: background,
      surface: surface,
      surfaceHigh: surfaceHigh,
      accent: accentColor,
      onSurface: onSurface,
      onAccent: onAccent,
      primary: oklchToColor(
        Oklch(
          dominant.color.l.clamp(0.35, 0.6),
          dominant.color.c.clamp(0.04, 0.16),
          dominant.color.h,
        ),
      ),
      isDark: bg.l < 0.5,
    );
  }
}
