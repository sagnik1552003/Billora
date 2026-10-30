import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../app/theme/tokens.dart';

enum WindowSize { compact, medium, expanded }

extension ResponsiveContext on BuildContext {
  WindowSize get windowSize {
    final width = MediaQuery.sizeOf(this).width;
    if (width >= Breakpoints.expanded) return WindowSize.expanded;
    if (width >= Breakpoints.medium) return WindowSize.medium;
    return WindowSize.compact;
  }

  /// Horizontal padding that keeps reading content at most
  /// [Breakpoints.maxContentWidth] wide and centred on tablets, while
  /// phones get the normal gutter. Works for slivers, where a
  /// `ConstrainedBox` can't be used.
  EdgeInsets get contentPadding {
    final width = MediaQuery.sizeOf(this).width;
    final side =
        math.max(Space.gutter, (width - Breakpoints.maxContentWidth) / 2);
    return EdgeInsets.symmetric(horizontal: side);
  }

  /// Space reserved under scrolling content for the floating nav bar.
  double get navBarClearance => MediaQuery.paddingOf(this).bottom + 104;
}
