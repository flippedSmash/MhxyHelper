import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Design tokens for the "Paper + Signal" light productivity theme.
class T {
  T._();

  // Paper / surface
  static const paper = Color(0xFFF4F2ED);
  static const paperDeep = Color(0xFFECE9E1);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFFAF9F6);
  static const surfaceSink = Color(0xFFF2F0EA);

  // Ink
  static const ink = Color(0xFF1B1C19);
  static const ink2 = Color(0xFF2D2E2A);
  static const ink3 = Color(0xFF55564F);
  static const muted = Color(0xFF7A7B74);
  static const muted2 = Color(0xFFA0A199);

  // Lines
  static const line = Color(0x171B1C19); // rgba(27,28,25,.09)
  static const lineStrong = Color(0x291B1C19); // .16
  static const lineEm = Color(0x421B1C19); // .26

  // Signal accent
  static const accent = Color(0xFFE24B2A);
  static const accentDeep = Color(0xFFC23B1D);
  static const accentSoft = Color(0xFFFCEBE5);
  static const accentTint = Color(0xFFFDF4F0);

  // Supporting tones
  static const blue = Color(0xFF2E5B9A);
  static const blueSoft = Color(0xFFE9F0F8);
  static const amber = Color(0xFF97631A);
  static const amberSoft = Color(0xFFF8EFD9);
  static const green = Color(0xFF2C7457);
  static const greenSoft = Color(0xFFE6F2EB);

  // Dark stage
  static const stage = Color(0xFF171815);
  static const stage2 = Color(0xFF20221D);
  static const stage3 = Color(0xFF2A2C26);
  static const bone = Color(0xFFFFFDF8);

  static const danger = Color(0xFFC53A1D);

  static const sansFallback = <String>[
    'PingFang SC',
    'Microsoft YaHei',
    'Noto Sans SC',
    'Noto Sans CJK SC',
    'Segoe UI',
    'Roboto',
  ];
  static const monoFamily = 'SF Mono';
  static const monoFallback = <String>['Menlo', 'Consolas', 'Roboto Mono', 'Courier New'];

  static TextStyle sans({
    double size = 13.5,
    FontWeight weight = FontWeight.w400,
    Color color = ink,
    double? height,
    double? letterSpacing,
    bool tabular = false,
    TextDecoration? decoration,
  }) {
    return TextStyle(
      fontFamily: 'PingFang SC',
      fontFamilyFallback: sansFallback,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );
  }

  static TextStyle mono({
    double size = 11,
    FontWeight weight = FontWeight.w600,
    Color color = ink3,
    double? height,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: monoFamily,
      fontFamilyFallback: monoFallback,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static const List<BoxShadow> shadowSm = [
    BoxShadow(color: Color(0x0D1B1C19), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0A1B1C19), blurRadius: 6, offset: Offset(0, 2)),
  ];

  static const List<BoxShadow> shadowMd = [
    BoxShadow(color: Color(0x141B1C19), blurRadius: 24, offset: Offset(0, 10), spreadRadius: -12),
    BoxShadow(color: Color(0x0D1B1C19), blurRadius: 4, offset: Offset(0, 2)),
  ];
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: T.paper,
    colorScheme: const ColorScheme.light(
      primary: T.accent,
      onPrimary: T.bone,
      secondary: T.ink,
      surface: T.surface,
      onSurface: T.ink,
      error: T.danger,
    ),
    splashFactory: NoSplash.splashFactory,
    hoverColor: Colors.transparent,
    highlightColor: Colors.transparent,
    splashColor: Colors.transparent,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: T.ink, displayColor: T.ink),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: T.accent,
      selectionColor: Color(0x38E24B2A),
      selectionHandleColor: T.accent,
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 500),
      decoration: BoxDecoration(color: T.ink.withValues(alpha: 0.94), borderRadius: BorderRadius.circular(8)),
      textStyle: T.sans(size: 12, color: T.bone, weight: FontWeight.w500),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
  );
}

class NoScrollbarBehavior extends ScrollBehavior {
  const NoScrollbarBehavior();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) => child;

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
  };
}
