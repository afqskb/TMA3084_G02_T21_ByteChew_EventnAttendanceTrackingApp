import 'package:material_ui/material_ui.dart';

/// Custom color tokens that are not covered by [ColorScheme].
/// Every token is defined for BOTH light and dark mode.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.pageStart,
    required this.pageMid,
    required this.pageEnd,
    required this.panel,
    required this.panelAlt,
    required this.border,
    required this.accentText,
    required this.accentStart,
    required this.accentEnd,
    required this.onAccent,
    required this.cardTop,
    required this.cardBottom,
    required this.drawerStart,
    required this.drawerMid,
    required this.drawerEnd,
  });

  final Color pageStart, pageMid, pageEnd; // screen background gradient
  final Color panel; // search bar, chips, info panels
  final Color panelAlt; // popups, small badges, avatar backgrounds
  final Color border; // outlines and dividers
  final Color accentText; // blue text/icons that must stay legible
  final Color accentStart, accentEnd; // brand gradient (buttons, selected chip)
  final Color onAccent; // text/icons on the brand gradient
  final Color cardTop, cardBottom; // event card gradient
  final Color drawerStart, drawerMid, drawerEnd; // drawer gradient

  static const dark = AppColors(
    pageStart: Color(0xff111936),
    pageMid: Color(0xff030408),
    pageEnd: Color(0xff17286c),
    panel: Color(0xff090d18),
    panelAlt: Color(0xff101b49),
    border: Color(0xff304d9e),
    accentText: Color(0xff82aaff),
    accentStart: Color(0xff6a8dff),
    accentEnd: Color(0xff2a55e8),
    onAccent: Color(0xffffffff),
    cardTop: Color(0xff0c101c),
    cardBottom: Color(0xff05070d),
    drawerStart: Color(0xff0a1026),
    drawerMid: Color(0xff04060f),
    drawerEnd: Color(0xff02030a),
  );

  static const light = AppColors(
    pageStart: Color(0xffe3ecfc),
    pageMid: Color(0xfff3f7fd),
    pageEnd: Color(0xffd6e3fa),
    panel: Color(0xffffffff),
    panelAlt: Color(0xffe8eefb),
    border: Color(0xffbccbea),
    accentText: Color(0xff2457c5),
    accentStart: Color(0xff6a8dff),
    accentEnd: Color(0xff2a55e8),
    onAccent: Color(0xffffffff),
    cardTop: Color(0xffffffff),
    cardBottom: Color(0xfff3f7fd),
    drawerStart: Color(0xfff3f7fd),
    drawerMid: Color(0xffffffff),
    drawerEnd: Color(0xffe3ecfc),
  );

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      pageStart: l(pageStart, other.pageStart),
      pageMid: l(pageMid, other.pageMid),
      pageEnd: l(pageEnd, other.pageEnd),
      panel: l(panel, other.panel),
      panelAlt: l(panelAlt, other.panelAlt),
      border: l(border, other.border),
      accentText: l(accentText, other.accentText),
      accentStart: l(accentStart, other.accentStart),
      accentEnd: l(accentEnd, other.accentEnd),
      onAccent: l(onAccent, other.onAccent),
      cardTop: l(cardTop, other.cardTop),
      cardBottom: l(cardBottom, other.cardBottom),
      drawerStart: l(drawerStart, other.drawerStart),
      drawerMid: l(drawerMid, other.drawerMid),
      drawerEnd: l(drawerEnd, other.drawerEnd),
    );
  }
}

extension AppColorsContext on BuildContext {
  AppColors get appColors => Theme.of(this).extension<AppColors>()!;
}

class AppThemes {
  static final ThemeData light = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF2457C5),
      brightness: Brightness.light,
    ),
    extensions: const [AppColors.light],
    scaffoldBackgroundColor: const Color(0xFFF3F7FD),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: Color(0xFF173A78),
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFFF8FAFD),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFDCE4F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFDCE4F0)),
      ),
    ),
  );

  static final ThemeData dark = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF7EA6FF),
      brightness: Brightness.dark,
      surface: const Color(0xFF172235),
    ),
    extensions: const [AppColors.dark],
    scaffoldBackgroundColor: const Color(0xFF0D1524),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF111C2E),
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: const Color(0xFF172235),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF202E43),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF35445B)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF35445B)),
      ),
    ),
  );
}
