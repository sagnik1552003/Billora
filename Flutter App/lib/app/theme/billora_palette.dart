import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Brand + semantic colours that Material's [ColorScheme] has no slot for.
///
/// Semantics drive the palette, not decoration:
///  * **emerald** — money that is settled / received (evolved from the
///    original Billora green `#56B253`)
///  * **coral** — money still owed to the shop (khata dues)
///  * **violet** — camera / detection features
///  * **cyan** — informational accents
@immutable
class BilloraPalette extends ThemeExtension<BilloraPalette> {
  const BilloraPalette({
    required this.emerald,
    required this.coral,
    required this.violet,
    required this.cyan,
    required this.amber,
    required this.ambientA,
    required this.ambientB,
    required this.ambientC,
    required this.canvas,
    required this.glassFill,
    required this.glassFillStrong,
    required this.glassBorder,
    required this.glassHighlight,
    required this.glassShadow,
    required this.textMuted,
    required this.skeleton,
    required this.blurSigma,
  });

  final Color emerald;
  final Color coral;
  final Color violet;
  final Color cyan;
  final Color amber;

  /// Three ambient glows painted behind all content.
  final Color ambientA;
  final Color ambientB;
  final Color ambientC;

  /// Solid base under the ambient glows.
  final Color canvas;

  /// Translucent surface for cards over the static background.
  final Color glassFill;

  /// Higher-opacity fill for blurred chrome (nav bar, sheets) so text stays
  /// readable over *moving* content.
  final Color glassFillStrong;
  final Color glassBorder;

  /// Top-edge sheen that sells the "glass" depth.
  final Color glassHighlight;
  final Color glassShadow;
  final Color textMuted;
  final Color skeleton;
  final double blurSigma;

  // Gradients that carry white text/icons use the same deep stops in both
  // themes: the dark-mode accents are light tints, and white on them fails
  // contrast (seen on "New sale" in a dark-mode render review).
  static const deepEmerald = Color(0xFF047857);
  static const deepViolet = Color(0xFF6D28D9);
  static const deepCyan = Color(0xFF0E7490);

  LinearGradient get brandGradient => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [deepEmerald, deepCyan],
      );

  LinearGradient get scanGradient => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [deepViolet, deepCyan],
      );

  // Light-mode semantic colours are used for *text* (amounts, labels), so
  // they're the deeper shades that clear WCAG AA 4.5:1 on white glass —
  // enforced by test/app/palette_contrast_test.dart. Vibrancy in light mode
  // comes from the ambient glows and gradients instead.
  static const light = BilloraPalette(
    emerald: Color(0xFF047857),
    coral: Color(0xFFC81E3A),
    violet: Color(0xFF6D28D9),
    cyan: Color(0xFF0E7490),
    amber: Color(0xFFB45309),
    ambientA: Color(0xFF6EE7B7),
    ambientB: Color(0xFFA5B4FC),
    ambientC: Color(0xFF67E8F9),
    canvas: Color(0xFFF3F6FA),
    glassFill: Color(0xB8FFFFFF),
    glassFillStrong: Color(0xD9FFFFFF),
    glassBorder: Color(0x99FFFFFF),
    glassHighlight: Color(0xCCFFFFFF),
    glassShadow: Color(0x1A0F172A),
    textMuted: Color(0xFF5B6475),
    skeleton: Color(0x140F172A),
    blurSigma: 24,
  );

  static const dark = BilloraPalette(
    emerald: Color(0xFF34D399),
    coral: Color(0xFFFF7A7F),
    violet: Color(0xFFA78BFA),
    cyan: Color(0xFF22D3EE),
    amber: Color(0xFFFBBF24),
    ambientA: Color(0xFF047857),
    ambientB: Color(0xFF4C1D95),
    ambientC: Color(0xFF0E7490),
    canvas: Color(0xFF070B14),
    glassFill: Color(0x1FFFFFFF),
    glassFillStrong: Color(0xB3121826),
    glassBorder: Color(0x26FFFFFF),
    glassHighlight: Color(0x33FFFFFF),
    glassShadow: Color(0x66000000),
    textMuted: Color(0xFFBAC2D0),
    skeleton: Color(0x1AFFFFFF),
    blurSigma: 28,
  );

  @override
  BilloraPalette copyWith({Color? emerald, Color? coral}) => BilloraPalette(
        emerald: emerald ?? this.emerald,
        coral: coral ?? this.coral,
        violet: violet,
        cyan: cyan,
        amber: amber,
        ambientA: ambientA,
        ambientB: ambientB,
        ambientC: ambientC,
        canvas: canvas,
        glassFill: glassFill,
        glassFillStrong: glassFillStrong,
        glassBorder: glassBorder,
        glassHighlight: glassHighlight,
        glassShadow: glassShadow,
        textMuted: textMuted,
        skeleton: skeleton,
        blurSigma: blurSigma,
      );

  @override
  BilloraPalette lerp(BilloraPalette? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return BilloraPalette(
      emerald: c(emerald, other.emerald),
      coral: c(coral, other.coral),
      violet: c(violet, other.violet),
      cyan: c(cyan, other.cyan),
      amber: c(amber, other.amber),
      ambientA: c(ambientA, other.ambientA),
      ambientB: c(ambientB, other.ambientB),
      ambientC: c(ambientC, other.ambientC),
      canvas: c(canvas, other.canvas),
      glassFill: c(glassFill, other.glassFill),
      glassFillStrong: c(glassFillStrong, other.glassFillStrong),
      glassBorder: c(glassBorder, other.glassBorder),
      glassHighlight: c(glassHighlight, other.glassHighlight),
      glassShadow: c(glassShadow, other.glassShadow),
      textMuted: c(textMuted, other.textMuted),
      skeleton: c(skeleton, other.skeleton),
      blurSigma: lerpDouble(blurSigma, other.blurSigma, t)!,
    );
  }
}

extension ThemeContext on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  BilloraPalette get palette => Theme.of(this).extension<BilloraPalette>()!;
}
