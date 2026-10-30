import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import '../pressable.dart';

/// The single primitive behind every glass element in Billora.
///
/// Two deliberate rules (ADR-009, ADR-014):
///  1. **Blur is opt-in.** `BackdropFilter` re-samples everything behind it
///     each frame; twenty blurred cards in a scrolling list is a reliable way
///     to drop frames on a budget Android phone. Cards sitting over the
///     static ambient background use a translucent fill only — visually
///     almost identical. Real blur ([blur] = true) is reserved for chrome
///     that floats over *moving* content: nav bar, sheets, dialogs.
///  2. **High contrast wins over aesthetics.** When the OS asks for higher
///     contrast, surfaces become opaque and borders stronger.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(Radii.l)),
    this.padding,
    this.blur = false,
    this.strong = false,
    this.tint,
    this.shadow = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;

  /// Apply a real backdrop blur. Use only for floating chrome.
  final bool blur;

  /// Use the higher-opacity fill (for surfaces over moving content).
  final bool strong;

  /// Optional colour wash, e.g. a faint coral for an overdue card.
  final Color? tint;

  /// Off by default: a drop shadow *under* a translucent surface shows
  /// through it as a ghost inner rectangle (caught in a render review).
  /// Only enable for near-opaque surfaces.
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final highContrast = MediaQuery.highContrastOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Color fill = strong || blur ? p.glassFillStrong : p.glassFill;
    if (tint != null) {
      fill = Color.alphaBlend(tint!.withOpacity(isDark ? 0.14 : 0.08), fill);
    }
    if (highContrast) {
      fill = isDark ? const Color(0xFF121826) : Colors.white;
    }

    final decoration = BoxDecoration(
      borderRadius: borderRadius,
      // A faint top-down sheen gives the surface its "pane of glass" depth.
      gradient: highContrast
          ? null
          : LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, 0.45],
              colors: [
                Color.alphaBlend(p.glassHighlight.withOpacity(0.35), fill),
                fill
              ],
            ),
      color: highContrast ? fill : null,
      border: Border.all(
        color: highContrast
            ? Theme.of(context).colorScheme.onSurface.withOpacity(0.4)
            : p.glassBorder,
        width: highContrast ? 1.5 : 1,
      ),
    );

    Widget surface = DecoratedBox(
      decoration: decoration,
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );

    if (blur && !highContrast) {
      surface = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: p.blurSigma, sigmaY: p.blurSigma),
          child: surface,
        ),
      );
    }

    if (!shadow) return surface;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
              color: p.glassShadow,
              blurRadius: 30,
              offset: const Offset(0, 12),
              spreadRadius: -12),
        ],
      ),
      child: surface,
    );
  }
}

/// A [GlassSurface] that can be tapped, with press-scale feedback, ink
/// ripple clipped to the shape, and a semantic label for screen readers.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(Space.l),
    this.borderRadius = const BorderRadius.all(Radius.circular(Radii.l)),
    this.tint,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final Color? tint;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final interactive = onTap != null || onLongPress != null;
    Widget content = Padding(padding: padding, child: child);
    if (interactive) {
      content = Material(
        type: MaterialType.transparency,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, onLongPress: onLongPress, child: content),
      );
    }

    Widget card =
        GlassSurface(borderRadius: borderRadius, tint: tint, child: content);
    if (interactive) card = Pressable(child: card);

    return Semantics(
      button: interactive,
      label: semanticLabel,
      container: true,
      child: card,
    );
  }
}
