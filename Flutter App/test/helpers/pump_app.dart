import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:billora/app/theme/app_theme.dart';

extension PumpApp on WidgetTester {
  /// Pumps [child] inside the real theme and a ProviderScope.
  ///
  /// Animations are disabled through MediaQuery — the same switch the OS
  /// "reduce motion" setting flips — so entrance/count-up animations render
  /// their final state immediately and leave no pending timers.
  Future<void> pumpApp(
    Widget child, {
    List<Override> overrides = const [],
    bool highContrast = false,
  }) {
    return pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: true, highContrast: highContrast),
            child: child!,
          ),
          home: Scaffold(body: child),
        ),
      ),
    );
  }
}
