import 'package:material_ui/material_ui.dart';

/// Spacing, sizing and motion tokens from the v2.1 design addendum.
///
/// Every number here comes from the addendum's tables, so the app stays on the
/// 4dp grid and the phone/desktop rules live in one place.
class Tok {
  const Tok._();

  // Grid
  static const double unit = 4;
  static const double touch = 44; // minimum touch target (44 x 44)

  // Rhythm
  static const double related = 8; // two related items
  static const double group = 12; // two items in a group (phone)
  static const double groupWide = 16;
  static const double beforeSection = 24;
  static const double beforeSectionWide = 32;
  static const double sectionTitleGap = 8;
  static const double sectionTitleGapWide = 12;
  static const double row = 64; // list row (phone)
  static const double rowWide = 56;
  static const double cardPhone = 140;
  static const double cardWide = 217;
  static const double miniPlayerPhone = 64;
  static const double miniPlayerWide = 96;

  // Motion (addendum section 4)
  static const Duration paletteFade = Duration(milliseconds: 600);
  static const Duration paletteStagger = Duration(milliseconds: 80);
  static const Duration trackSwap = Duration(milliseconds: 240);
  static const Duration coverOpen = Duration(milliseconds: 300);
  static const Duration coverClose = Duration(milliseconds: 260);
  static const Duration press = Duration(milliseconds: 100);
  static const Duration likePop = Duration(milliseconds: 180);
  static const Duration hover = Duration(milliseconds: 120);
  static const Duration seekSettle = Duration(milliseconds: 200);
}

/// Radius tokens (addendum section 3).
class Rad {
  const Rad._();
  static const double thumb = 4;
  static const double cardWide = 6;
  static const double album = 8;
  static const double panel = 10;
  static const double sheet = 16;
  static const double pill = 999;
}

/// Responsive breakpoints (addendum section 6).
class Breakpoints {
  const Breakpoints._();
  static const double tablet = 600;
  static const double sidebar = 905;
  static const double wide = 1240;
}

class Layout {
  final double width;
  const Layout(this.width);

  factory Layout.of(BuildContext context) =>
      Layout(MediaQuery.sizeOf(context).width);

  bool get isPhone => width < Breakpoints.tablet;
  bool get hasSidebar => width >= Breakpoints.sidebar;
  bool get hasRightBar => width >= Breakpoints.wide;

  double get edge => isPhone ? 16 : 32;
  double get groupGap => isPhone ? Tok.group : Tok.groupWide;
  double get sectionGap => isPhone ? Tok.beforeSection : Tok.beforeSectionWide;
  double get titleGap =>
      isPhone ? Tok.sectionTitleGap : Tok.sectionTitleGapWide;
  double get rowHeight => isPhone ? Tok.row : Tok.rowWide;
  double get miniPlayerHeight =>
      isPhone ? Tok.miniPlayerPhone : Tok.miniPlayerWide;
  double get cover => isPhone ? 328 : 344;
  double get sidebarWidth => hasRightBar ? 312 : 72;
  double get rightBarWidth => 344;
  double get maxContentWidth => 1184;

  /// Column count from the addendum: cards never narrower than [minCard]
  /// (180dp for album cards).
  int columnsFor(double minCard, {int max = 5}) {
    final available = width - 2 * edge;
    var n = 1;
    while (n < max && (available - n * groupGap) / (n + 1) >= minCard) {
      n++;
    }
    return n;
  }

  /// Card width that fills the row exactly for [columns].
  double cardWidthFor(int columns) {
    final available = width - 2 * edge - (columns - 1) * groupGap;
    return available / columns;
  }
}

/// Type scale (addendum section 2). Line heights are the addendum's own
/// numbers; Arabic uses the documented 1.35 line height, Latin 1.25.
class TypeScale {
  final bool arabic;
  const TypeScale({this.arabic = false});

  static const String family = 'PlexArabic';
  double get _lh => arabic ? 1.35 : 1.25;

  TextStyle _s(double size, int weight, {double? line, Color? color}) {
    final base = line ?? size * 1.4;
    return TextStyle(
      fontFamily: family,
      fontSize: size,
      height: (base * _lh) / size,
      fontWeight: FontWeight.values[(weight ~/ 100) - 1],
      color: color,
    );
  }

  TextStyle get display => _s(32, 700, line: 40);
  TextStyle get screenTitle => _s(24, 700, line: 32);
  TextStyle get nowPlayingTitle => _s(18, 600, line: 28);
  TextStyle get sectionTitle => _s(16, 700, line: 24);
  TextStyle get cardTitle => _s(15, 600, line: 22);
  TextStyle get body => _s(14, 400, line: 20);
  TextStyle get secondary => _s(13, 500, line: 18);
  TextStyle get caption => _s(12, 500, line: 16);
}
