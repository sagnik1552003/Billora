import 'package:flutter/animation.dart';

/// Spacing scale (4-pt grid). Widgets use these instead of literals so the
/// rhythm of the UI can be tuned in one place.
abstract final class Space {
  static const double xxs = 2;
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;

  /// Horizontal page gutter on phones.
  static const double gutter = 20;
}

abstract final class Radii {
  static const double s = 12;
  static const double m = 18;
  static const double l = 26;
  static const double xl = 34;
  static const double pill = 999;
}

/// Motion tokens. Short and purposeful — nothing in Billora animates longer
/// than [slow], because a shopkeeper with a queue is waiting on every frame.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);

  /// Delay between staggered list items on first appearance.
  static const Duration stagger = Duration(milliseconds: 40);

  static const Curve emphasized = Curves.easeOutCubic;
  static const Curve standard = Curves.easeInOut;
}

/// Layout breakpoints (Material 3 window size classes).
abstract final class Breakpoints {
  static const double medium = 600;
  static const double expanded = 840;

  /// Forms and reading content never stretch wider than this.
  static const double maxContentWidth = 720;
}

/// Minimum interactive size (Material / WCAG 2.5.8 guidance).
const double kMinTouchTarget = 48;
