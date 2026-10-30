import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'state_views.dart';

/// Renders the four states every async screen must handle — loading, error,
/// empty, data — from a single [AsyncValue]. Centralising this is what makes
/// "no endless spinners, every error has a retry" a property of the app
/// rather than a per-screen discipline.
///
/// On refresh (pull-to-refresh / invalidate) previous data stays on screen
/// instead of flashing back to a skeleton.
class AsyncValueSliver<T> extends StatelessWidget {
  const AsyncValueSliver({
    super.key,
    required this.value,
    required this.data,
    required this.loading,
    this.onRetry,
    this.isEmpty,
    this.empty,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;

  /// Box widget shown while the first load is in flight (usually a skeleton).
  final Widget loading;
  final VoidCallback? onRetry;
  final bool Function(T data)? isEmpty;

  /// Box widget shown when [isEmpty] returns true.
  final Widget? empty;

  @override
  Widget build(BuildContext context) {
    return value.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      // A failed refresh keeps showing the last good data (the caller shows
      // a snackbar); only a failed *first* load shows the error state.
      skipError: true,
      loading: () => SliverToBoxAdapter(child: loading),
      error: (error, _) => SliverFillRemaining(
        hasScrollBody: false,
        child: ErrorState(error: error, onRetry: onRetry),
      ),
      data: (value) {
        if (empty != null && (isEmpty?.call(value) ?? false)) {
          return SliverFillRemaining(hasScrollBody: false, child: empty);
        }
        return data(value);
      },
    );
  }
}
