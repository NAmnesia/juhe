import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../archive/archive_design.dart';

/// 「聚合」应用主题 —— 复刻 D:\wenku 的档案式单色浅/深双主题 + 液态玻璃规范
class AppTheme {
  AppTheme._();

  static SystemUiOverlayStyle systemUiOverlayStyle(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: brightness,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness:
          dark ? Brightness.light : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    );
  }

  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final bg = dark ? ArchiveDesign.darkBackground : ArchiveDesign.background;
    final surface = dark ? ArchiveDesign.darkSurface : ArchiveDesign.surface;
    final sunken = dark ? ArchiveDesign.darkRaised : ArchiveDesign.sunken;
    final ink = dark ? ArchiveDesign.darkInk : ArchiveDesign.ink;
    final muted = dark ? ArchiveDesign.darkMuted : ArchiveDesign.muted;
    final hairline = dark ? ArchiveDesign.darkOutline : ArchiveDesign.hairline;

    final baseScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF202020),
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
      primary: dark ? Colors.white : ink,
      onPrimary: dark ? ink : Colors.white,
      surface: surface,
      onSurface: ink,
      onSurfaceVariant: muted,
    );

    final scheme = baseScheme.copyWith(
      primaryContainer: sunken,
      onPrimaryContainer: ink,
      secondaryContainer: sunken,
      onSecondaryContainer: ink,
      outline: hairline,
      outlineVariant: hairline,
      error: ArchiveDesign.constructivistRed,
      onError: Colors.white,
      surfaceTint: Colors.transparent,
      surfaceContainerLowest: bg,
      surfaceContainerLow: surface,
      surfaceContainer: sunken,
      surfaceContainerHighest:
          dark ? ArchiveDesign.darkRaisedHigh : const Color(0xFFE4E2DA),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: brightness,
        primaryColor: scheme.primary,
        primaryContrastingColor: scheme.onPrimary,
        scaffoldBackgroundColor: surface,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: ink,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: ArchiveDesign.panelRadiusAll,
          side: BorderSide(color: hairline, width: 0.6),
        ),
      ),
      dividerColor: hairline,
      dividerTheme: DividerThemeData(
        color: hairline,
        thickness: 0.6,
        space: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(
          borderRadius: ArchiveDesign.panelRadiusAll,
          borderSide: BorderSide(color: hairline, width: 0.8),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: ArchiveDesign.panelRadiusAll,
          borderSide: BorderSide(color: hairline, width: 0.8),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: ArchiveDesign.panelRadiusAll,
          borderSide: BorderSide(color: ink, width: 1.2),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? ArchiveDesign.darkRaisedHigh : ArchiveDesign.ink,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          height: 1.4,
        ),
        actionTextColor: ArchiveDesign.milk,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: ArchiveDesign.panelRadiusAll,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: muted,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
        ),
      ),
      splashFactory: InkRipple.splashFactory,
      textTheme: TextTheme(
        displaySmall: TextStyle(
          fontSize: 44,
          fontWeight: FontWeight.w800,
          height: 1.0,
          letterSpacing: -1.2,
          color: ink,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        headlineLarge: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          height: 1.18,
          letterSpacing: -0.6,
          color: ink,
        ),
        headlineMedium: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          height: 1.25,
          letterSpacing: -0.3,
          color: ink,
        ),
        titleLarge: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          height: 1.3,
          color: ink,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          height: 1.35,
          color: ink,
        ),
        bodyLarge: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          height: 1.45,
          color: ink,
        ),
        bodyMedium: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w400,
          height: 1.45,
          color: muted,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          height: 1.4,
          color: muted,
        ),
        labelLarge: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        labelMedium: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: muted,
        ),
        labelSmall: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: muted,
        ),
      ),
    );
  }
}
