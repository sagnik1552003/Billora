import 'package:flutter/material.dart';

import 'billora_palette.dart';
import 'tokens.dart';

/// Builds the light and dark [ThemeData].
///
/// Pipeline: [BilloraPalette] (brand tokens) → [ColorScheme] (Material roles)
/// → component themes → widgets. Widgets read `context.colors` /
/// `context.palette`; no widget contains a hex literal.
abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light, BilloraPalette.light);
  static ThemeData dark() => _build(Brightness.dark, BilloraPalette.dark);

  static ThemeData _build(Brightness brightness, BilloraPalette p) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: p.emerald,
      brightness: brightness,
    ).copyWith(
      primary: p.emerald,
      onPrimary: isDark ? const Color(0xFF032016) : Colors.white,
      secondary: p.violet,
      tertiary: p.cyan,
      error: p.coral,
      surface: p.canvas,
      onSurface: isDark ? const Color(0xFFF1F4F9) : const Color(0xFF0F172A),
      onSurfaceVariant: p.textMuted,
      outlineVariant: p.glassBorder,
    );

    // Merge the scale with the platform typography first, so component
    // themes below get the platform font family (Roboto / SF) too — not a
    // style with no family, which a render review showed falling back.
    final text = ThemeData(brightness: brightness, useMaterial3: true)
        .textTheme
        .merge(_textTheme(scheme.onSurface, p.textMuted));

    final inputRadius = BorderRadius.circular(Radii.m);
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      textTheme: text,
      // Screens paint their own ambient background (GlassScaffold).
      scaffoldBackgroundColor: p.canvas,
      canvasColor: p.canvas,
      extensions: [p],
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: scheme.onSurface,
        titleTextStyle: text.titleLarge,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(kMinTouchTarget, 52),
          padding: const EdgeInsets.symmetric(horizontal: Space.xl),
          shape: const StadiumBorder(),
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(kMinTouchTarget, 52),
          padding: const EdgeInsets.symmetric(horizontal: Space.xl),
          shape: const StadiumBorder(),
          side: BorderSide(color: scheme.onSurface.withOpacity(0.18)),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? Colors.white.withOpacity(0.06)
            : Colors.white.withOpacity(0.75),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.l),
        border: border(scheme.onSurface.withOpacity(0.10)),
        enabledBorder: border(scheme.onSurface.withOpacity(0.10)),
        focusedBorder: border(scheme.primary, 1.6),
        errorBorder: border(scheme.error),
        focusedErrorBorder: border(scheme.error, 1.6),
        labelStyle: text.bodyMedium?.copyWith(color: p.textMuted),
        floatingLabelStyle: text.bodyMedium?.copyWith(color: scheme.primary),
        prefixIconColor: p.textMuted,
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.onSurface.withOpacity(0.10)),
        backgroundColor: p.glassFill,
        selectedColor: scheme.primary.withOpacity(isDark ? 0.28 : 0.14),
        labelStyle: text.labelMedium,
        showCheckmark: false,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
          selectedBackgroundColor:
              scheme.primary.withOpacity(isDark ? 0.28 : 0.14),
          selectedForegroundColor: scheme.primary,
          side: BorderSide(color: scheme.onSurface.withOpacity(0.12)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.m)),
        backgroundColor:
            isDark ? const Color(0xFF1C2333) : const Color(0xFF0F172A),
        contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
        actionTextColor: p.ambientA,
      ),
      dialogTheme: DialogTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.l)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      dividerTheme:
          DividerThemeData(color: scheme.onSurface.withOpacity(0.08), space: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
      listTileTheme: ListTileThemeData(
        iconColor: p.textMuted,
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodySmall,
        minVerticalPadding: Space.m,
      ),
    );
  }

  /// Type scale. The platform font (Roboto / SF Pro) is used on purpose —
  /// see ADR-009 — and the hierarchy comes from size + weight + tracking.
  static TextTheme _textTheme(Color onSurface, Color muted) {
    const tabular = [FontFeature.tabularFigures()];
    TextStyle s(double size, FontWeight w,
            {double h = 1.25, double ls = 0, Color? c}) =>
        TextStyle(
            fontSize: size,
            fontWeight: w,
            height: h,
            letterSpacing: ls,
            color: c ?? onSurface);

    return TextTheme(
      // Display: hero numbers (outstanding khata, bill total).
      displayLarge: s(48, FontWeight.w700, h: 1.05, ls: -1.4)
          .copyWith(fontFeatures: tabular),
      displayMedium: s(38, FontWeight.w700, h: 1.08, ls: -1.0)
          .copyWith(fontFeatures: tabular),
      displaySmall: s(30, FontWeight.w700, h: 1.1, ls: -0.6)
          .copyWith(fontFeatures: tabular),
      // Headline: screen titles.
      headlineLarge: s(30, FontWeight.w700, ls: -0.6),
      headlineMedium: s(26, FontWeight.w700, ls: -0.4),
      headlineSmall: s(22, FontWeight.w600, ls: -0.2),
      // Title: card headers, list primaries, stat values.
      titleLarge: s(19, FontWeight.w600, ls: -0.2),
      titleMedium: s(16, FontWeight.w600, ls: -0.1),
      titleSmall: s(14, FontWeight.w600),
      // Body.
      bodyLarge: s(16, FontWeight.w400, h: 1.4),
      bodyMedium: s(14, FontWeight.w400, h: 1.4),
      bodySmall: s(13, FontWeight.w400, h: 1.35, c: muted),
      // Label: buttons, chips, captions/overlines.
      labelLarge: s(15, FontWeight.w600, ls: 0.1),
      labelMedium: s(13, FontWeight.w500, ls: 0.1),
      labelSmall: s(11, FontWeight.w600, ls: 0.6, c: muted),
    );
  }
}

/// Style for money everywhere: tabular figures so digits don't jitter while
/// an amount animates, and so columns of amounts align.
extension MoneyStyle on TextStyle {
  TextStyle get money =>
      copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}
