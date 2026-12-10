import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// App appearance preference: follow OS, force light, or force neutral dark.
enum BaoAppearanceMode {
  system('system', '自动'),
  light('light', '浅色'),
  dark('dark', '深色');

  const BaoAppearanceMode(this.key, this.label);
  final String key;
  final String label;

  ThemeMode toThemeMode() {
    switch (this) {
      case BaoAppearanceMode.system:
        return ThemeMode.system;
      case BaoAppearanceMode.light:
        return ThemeMode.light;
      case BaoAppearanceMode.dark:
        return ThemeMode.dark;
    }
  }

  static BaoAppearanceMode fromKey(String? key) {
    for (final item in BaoAppearanceMode.values) {
      if (item.key == key) return item;
    }
    return BaoAppearanceMode.system;
  }
}

/// Three finalized pure-light multi-semantic palettes from the UI prototype,
/// paired with a native neutral dark mode (Hierarchy B: recessed #0C0C0E top
/// with elevated #19191B curved content sheet).
enum BaoPaletteId {
  cloudMulti('cloud-multi', '云雾多色'),
  apricotMulti('apricot-multi', '暖杏多色'),
  mintMulti('mint-multi', '薄荷多色');

  const BaoPaletteId(this.key, this.label);
  final String key;
  final String label;

  BaoPaletteId next() {
    final values = BaoPaletteId.values;
    return values[(index + 1) % values.length];
  }

  static BaoPaletteId fromKey(String? key) {
    for (final item in BaoPaletteId.values) {
      if (item.key == key) return item;
    }
    return BaoPaletteId.cloudMulti;
  }
}

@immutable
class BaoTokens extends ThemeExtension<BaoTokens> {
  const BaoTokens({
    required this.paletteId,
    this.isDark = false,
    this.sheetRim,
    required this.headBg,
    required this.headFg,
    required this.headMuted,
    required this.headPill,
    required this.canvas,
    required this.rowHover,
    required this.line,
    required this.lineStrong,
    required this.trackBg,
    required this.ink1,
    required this.ink2,
    required this.ink3,
    required this.navActive,
    required this.red,
    required this.blue,
    required this.violet,
    required this.emerald,
    required this.orange,
    required this.amber,
    required this.pink,
    required this.playerBg,
    required this.mask,
  });

  final BaoPaletteId paletteId;
  final bool isDark;
  final Color? sheetRim;
  final Color headBg;
  final Color headFg;
  final Color headMuted;
  final Color headPill;
  final Color canvas;
  final Color rowHover;
  final Color line;
  final Color lineStrong;
  final Color trackBg;
  final Color ink1;
  final Color ink2;
  final Color ink3;
  final Color navActive;
  final Color red;
  final Color blue;
  final Color violet;
  final Color emerald;
  final Color orange;
  final Color amber;
  final Color pink;
  final Color playerBg;
  final Color mask;

  static const cloud = BaoTokens(
    paletteId: BaoPaletteId.cloudMulti,
    headBg: Color(0xFFEAF0F8),
    headFg: Color(0xFF181D27),
    headMuted: Color(0xFF6C778B),
    headPill: Color(0xFFFFFFFF),
    canvas: Color(0xFFFFFFFF),
    rowHover: Color(0xFFFAFBFD),
    line: Color(0xFFEEF1F6),
    lineStrong: Color(0xFFE5EAF2),
    trackBg: Color(0xFFEDF1F7),
    ink1: Color(0xFF181D27),
    ink2: Color(0xFF5C6678),
    ink3: Color(0xFF959FB2),
    navActive: Color(0xFF2563EB),
    red: Color(0xFFE5484D),
    blue: Color(0xFF2563EB),
    violet: Color(0xFF7C3AED),
    emerald: Color(0xFF0D9F6E),
    orange: Color(0xFFEA580C),
    amber: Color(0xFFD97706),
    pink: Color(0xFFE11D74),
    playerBg: Color(0xFF232936),
    mask: Color(0x57121722),
  );

  static const apricot = BaoTokens(
    paletteId: BaoPaletteId.apricotMulti,
    headBg: Color(0xFFF6EFE6),
    headFg: Color(0xFF1F1D1A),
    headMuted: Color(0xFF7C7367),
    headPill: Color(0xFFFFFFFF),
    canvas: Color(0xFFFFFFFF),
    rowHover: Color(0xFFFBFBF9),
    line: Color(0xFFF0EDE7),
    lineStrong: Color(0xFFE6E2DA),
    trackBg: Color(0xFFEFECE6),
    ink1: Color(0xFF1C1E22),
    ink2: Color(0xFF5F646E),
    ink3: Color(0xFF969AA3),
    navActive: Color(0xFF0F766E),
    red: Color(0xFFE04F44),
    blue: Color(0xFF0284C7),
    violet: Color(0xFF6D5BD0),
    emerald: Color(0xFF0D9F6E),
    orange: Color(0xFFD96518),
    amber: Color(0xFFD07A08),
    pink: Color(0xFFD6336C),
    playerBg: Color(0xFF252830),
    mask: Color(0x5714161C),
  );

  static const mint = BaoTokens(
    paletteId: BaoPaletteId.mintMulti,
    headBg: Color(0xFFE7F3EE),
    headFg: Color(0xFF16211E),
    headMuted: Color(0xFF627871),
    headPill: Color(0xFFFFFFFF),
    canvas: Color(0xFFFFFFFF),
    rowHover: Color(0xFFF9FCFB),
    line: Color(0xFFECF2EF),
    lineStrong: Color(0xFFE1EAE6),
    trackBg: Color(0xFFEBF1EE),
    ink1: Color(0xFF16201D),
    ink2: Color(0xFF596964),
    ink3: Color(0xFF92A19C),
    navActive: Color(0xFF0D9F6E),
    red: Color(0xFFE5484D),
    blue: Color(0xFF2563EB),
    violet: Color(0xFF7C3AED),
    emerald: Color(0xFF0D9F6E),
    orange: Color(0xFFEA580C),
    amber: Color(0xFFD97706),
    pink: Color(0xFFE11D74),
    playerBg: Color(0xFF20292A),
    mask: Color(0x57101816),
  );

  /// Native neutral dark mode (Hierarchy B: recessed deep black #0C0C0E header
  /// + gently elevated #19191B curved sheet with subtle specular top rim,
  /// monochrome bare icons and restrained status accents).
  static const dark = BaoTokens(
    paletteId: BaoPaletteId.cloudMulti,
    isDark: true,
    sheetRim: Color(0x14FFFFFF),
    headBg: Color(0xFF0C0C0E),
    headFg: Color(0xE6FFFFFF),
    headMuted: Color(0x66FFFFFF),
    headPill: Color(0x14FFFFFF),
    canvas: Color(0xFF19191B),
    rowHover: Color(0x0AFFFFFF),
    line: Color(0x0FFFFFFF),
    lineStrong: Color(0x1CFFFFFF),
    trackBg: Color(0x17FFFFFF),
    ink1: Color(0xE6FFFFFF),
    ink2: Color(0x8FFFFFFF),
    ink3: Color(0x57FFFFFF),
    navActive: Color(0xEBFFFFFF),
    red: Color(0xFFE05858),
    blue: Color(0xD6FFFFFF),
    violet: Color(0xBAFFFFFF),
    emerald: Color(0xFF38B37A),
    orange: Color(0xFFE09145),
    amber: Color(0xFFD99B38),
    pink: Color(0xFFDF6C96),
    playerBg: Color(0xFF08080A),
    mask: Color(0xA6000000),
  );

  static BaoTokens ofPalette(BaoPaletteId id) {
    switch (id) {
      case BaoPaletteId.cloudMulti:
        return cloud;
      case BaoPaletteId.apricotMulti:
        return apricot;
      case BaoPaletteId.mintMulti:
        return mint;
    }
  }

  static BaoTokens of(BuildContext context) {
    return Theme.of(context).extension<BaoTokens>() ?? cloud;
  }

  SystemUiOverlayStyle get systemOverlayStyle =>
      (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: isDark
                ? Brightness.light
                : Brightness.dark,
            statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: canvas,
            systemNavigationBarIconBrightness: isDark
                ? Brightness.light
                : Brightness.dark,
          );

  ThemeData toThemeData() {
    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: canvas,
      canvasColor: canvas,
      splashFactory: NoSplash.splashFactory,
      highlightColor: rowHover,
      hoverColor: rowHover,
      dividerColor: line,
      colorScheme: isDark
          ? ColorScheme.dark(
              primary: navActive,
              secondary: blue,
              surface: canvas,
              error: red,
              onPrimary: const Color(0xFF141416),
              onSurface: ink1,
            )
          : ColorScheme.light(
              primary: navActive,
              secondary: blue,
              surface: canvas,
              error: red,
              onPrimary: Colors.white,
              onSurface: ink1,
            ),
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink1,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: systemOverlayStyle,
      ),
      extensions: <ThemeExtension<dynamic>>[this],
    );
  }

  @override
  BaoTokens copyWith({BaoPaletteId? paletteId}) => this;

  @override
  BaoTokens lerp(ThemeExtension<BaoTokens>? other, double t) {
    if (other is! BaoTokens) return this;
    return t < 0.5 ? this : other;
  }
}

/// Tabular numeric text style matching `.num` in prototype.
TextStyle numStyle(TextStyle base) {
  return base.copyWith(
    fontFeatures: const [FontFeature.tabularFigures()],
    letterSpacing: -0.2,
  );
}
