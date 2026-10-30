import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../../app/theme/billora_palette.dart';

/// The coloured light that glass surfaces sit on. Painted once and cached
/// behind a [RepaintBoundary]; it never animates, so scrolling content above
/// it doesn't trigger a repaint of the gradients.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key});

  /// Peak opacity of each glow. Shared with the contrast test so the test
  /// checks text against what is actually painted. Dark mode is lower
  /// because saturated glows on a near-black canvas eat into text contrast.
  static double glowStrength(Brightness brightness) =>
      brightness == Brightness.dark ? 0.45 : 0.6;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return RepaintBoundary(
      child: CustomPaint(
        isComplex: true,
        painter: _AmbientPainter(
          canvasColor: p.canvas,
          glows: [p.ambientA, p.ambientB, p.ambientC],
          isDark: Theme.of(context).brightness == Brightness.dark,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _AmbientPainter extends CustomPainter {
  _AmbientPainter(
      {required this.canvasColor, required this.glows, required this.isDark});

  final Color canvasColor;
  final List<Color> glows;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = canvasColor);
    final shortest = size.shortestSide;
    final strength = AmbientBackground.glowStrength(
        isDark ? Brightness.dark : Brightness.light);

    // Positions chosen so the strongest glow sits behind the top content
    // (hero metrics) and the screen fades to calm near the nav bar.
    final spots = [
      (
        Offset(size.width * 0.05, size.height * 0.06),
        shortest * 0.95,
        glows[0]
      ),
      (
        Offset(size.width * 0.98, size.height * 0.22),
        shortest * 0.85,
        glows[1]
      ),
      (
        Offset(size.width * 0.35, size.height * 0.95),
        shortest * 1.05,
        glows[2]
      ),
    ];

    for (final (center, radius, color) in spots) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [color.withOpacity(strength), color.withOpacity(0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(_AmbientPainter old) =>
      old.canvasColor != canvasColor ||
      old.isDark != isDark ||
      !listEquals(old.glows, glows);
}

/// A [Scaffold] on top of the ambient background. Every full-screen route
/// uses this so page transitions never reveal a blank canvas.
class GlassScaffold extends StatelessWidget {
  const GlassScaffold({
    super.key,
    required this.body,
    this.appBar,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.extendBody = false,
    this.resizeToAvoidBottomInset = true,
  });

  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;
  final bool extendBody;
  final bool resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(child: AmbientBackground()),
        Scaffold(
          backgroundColor: Colors.transparent,
          appBar: appBar,
          body: body,
          extendBody: extendBody,
          resizeToAvoidBottomInset: resizeToAvoidBottomInset,
          floatingActionButton: floatingActionButton,
          bottomNavigationBar: bottomNavigationBar,
        ),
      ],
    );
  }
}
