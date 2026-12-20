import 'package:material_ui/material_ui.dart';

import 'palette.dart';
import 'tokens.dart';

/// Builds the Material theme from a live [AppPalette].
class AppTheme {
  const AppTheme._();

  static ThemeData of(AppPalette palette, {bool arabic = false}) {
    final types = TypeScale(arabic: arabic);
    final scheme = ColorScheme(
      brightness: palette.isDark ? Brightness.dark : Brightness.light,
      primary: palette.accent,
      onPrimary: palette.onAccent,
      secondary: palette.accent,
      onSecondary: palette.onAccent,
      error: const Color(0xFFE46962),
      onError: const Color(0xFF1A0503),
      surface: palette.background,
      onSurface: palette.onSurface,
      surfaceContainerLowest: palette.background,
      surfaceContainerLow: palette.surface,
      surfaceContainer: palette.surface,
      surfaceContainerHigh: palette.surfaceHigh,
      surfaceContainerHighest: palette.surfaceHigh,
      onSurfaceVariant: palette.onSurface.withValues(alpha: 0.70),
      outline: palette.onSurface.withValues(alpha: 0.18),
      outlineVariant: palette.onSurface.withValues(alpha: 0.10),
      shadow: const Color(0x66000000),
      scrim: const Color(0x99000000),
      inverseSurface: palette.onSurface,
      onInverseSurface: palette.background,
      inversePrimary: palette.primary,
    );

    TextStyle withColor(TextStyle s, Color color) => s.copyWith(color: color);

    final textTheme = TextTheme(
      displayMedium: withColor(types.display, palette.onSurface),
      headlineMedium: withColor(types.screenTitle, palette.onSurface),
      headlineSmall: withColor(types.nowPlayingTitle, palette.onSurface),
      titleMedium: withColor(types.sectionTitle, palette.onSurface),
      titleSmall: withColor(types.cardTitle, palette.onSurface),
      bodyMedium: withColor(types.body, palette.onSurface),
      bodySmall: withColor(types.secondary, palette.muted),
      labelSmall: withColor(types.caption, palette.faint),
      labelLarge: withColor(types.secondary, palette.onSurface),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.background,
      canvasColor: palette.background,
      fontFamily: TypeScale.family,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[palette],
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      splashColor: Colors.transparent,
      dividerTheme: DividerThemeData(
        color: palette.hairline,
        thickness: 0.5,
        space: 0.5,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: withColor(types.screenTitle, palette.onSurface),
        iconTheme: IconThemeData(color: palette.onSurface, size: 22),
      ),
      iconTheme: IconThemeData(color: palette.onSurface, size: 22),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(palette.onSurface),
          overlayColor: WidgetStatePropertyAll(
            palette.onSurface.withValues(alpha: 0.08),
          ),
          minimumSize: const WidgetStatePropertyAll(Size(Tok.touch, Tok.touch)),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: palette.accent,
        inactiveTrackColor: palette.onSurface.withValues(alpha: 0.18),
        thumbColor: palette.onSurface,
        overlayColor: palette.accent.withValues(alpha: 0.12),
        trackHeight: 2,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.onAccent
              : palette.onSurface.withValues(alpha: 0.7),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.accent
              : palette.onSurface.withValues(alpha: 0.14),
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.accent,
        linearTrackColor: palette.onSurface.withValues(alpha: 0.14),
        circularTrackColor: palette.onSurface.withValues(alpha: 0.14),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.surfaceHigh,
        contentTextStyle: withColor(types.body, palette.onSurface),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rad.panel),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Rad.sheet)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surfaceHigh,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: withColor(types.sectionTitle, palette.onSurface),
        contentTextStyle: withColor(types.body, palette.onSurface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rad.sheet),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.onSurface.withValues(alpha: 0.06),
        hintStyle: withColor(types.body, palette.faint),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Rad.panel),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Rad.panel),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Rad.panel),
          borderSide: BorderSide(color: palette.accent.withValues(alpha: 0.6)),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: palette.onSurface,
        textColor: palette.onSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: palette.accent,
        selectionColor: palette.accent.withValues(alpha: 0.3),
        selectionHandleColor: palette.accent,
      ),
    );
  }
}

extension PaletteContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>() ?? AppPalette.fallback;
  Layout get layout => Layout.of(this);
  TypeScale get types => TypeScale(arabic: Localizations.localeOf(this).languageCode == 'ar');
}
