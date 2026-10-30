import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:billora/app/theme/app_theme.dart';
import 'package:billora/app/theme/billora_palette.dart';
import 'package:billora/core/widgets/glass/ambient_background.dart';

/// WCAG 2.x contrast ratio.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Accessibility guard for the glass aesthetic: semantic colours are used
/// for text (amounts, "Settled", errors), so they must stay readable on the
/// glass fill composited over the canvas — the worst realistic background.
void main() {
  for (final (name, palette, onSurface, brightness) in [
    (
      'light',
      BilloraPalette.light,
      AppTheme.light().colorScheme.onSurface,
      Brightness.light
    ),
    (
      'dark',
      BilloraPalette.dark,
      AppTheme.dark().colorScheme.onSurface,
      Brightness.dark
    ),
  ]) {
    group('$name palette', () {
      final card = Color.alphaBlend(palette.glassFill, palette.canvas);
      // Also check over the centre of the brightest glow, at the opacity the
      // background actually paints (the dark-mode check here caught muted
      // text at 3.1:1 during the refactor).
      final cardOverGlow = Color.alphaBlend(
        palette.glassFill,
        Color.alphaBlend(
            palette.ambientA
                .withOpacity(AmbientBackground.glowStrength(brightness)),
            palette.canvas),
      );

      test('body text and muted text meet AA (4.5:1)', () {
        for (final bg in [card, cardOverGlow]) {
          expect(contrast(onSurface, bg), greaterThanOrEqualTo(4.5));
          expect(contrast(palette.textMuted, bg), greaterThanOrEqualTo(4.5));
        }
      });

      test('semantic text colours meet AA (4.5:1)', () {
        for (final color in [
          palette.coral,
          palette.emerald,
          palette.violet,
          palette.cyan,
          palette.amber
        ]) {
          expect(
            contrast(color, card),
            greaterThanOrEqualTo(4.5),
            reason: '$color on $card',
          );
        }
      });
    });
  }

  test('white text on action gradients meets AA in both themes', () {
    // The gradient stops are theme-independent on purpose (see palette).
    for (final stop in [
      ...BilloraPalette.light.scanGradient.colors,
      ...BilloraPalette.dark.brandGradient.colors,
    ]) {
      expect(contrast(Colors.white, stop), greaterThanOrEqualTo(4.5),
          reason: '$stop');
    }
  });
}
