import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/data/auth_repository.dart';
import '../features/auth/domain/shopkeeper.dart';

/// Holds all of the app's state for one account.
///
/// Signing in or out swaps the whole [ProviderScope], so the khata,
/// inventory, cart and navigation of one account are thrown away before the
/// next one loads. Nothing has to remember to clear itself.
class SessionScope extends StatefulWidget {
  const SessionScope({
    super.key,
    required this.auth,
    required this.child,
    this.overrides = const [],
  });

  /// Null when Supabase isn't configured.
  final AuthRepository? auth;
  final Widget child;

  /// Extra provider overrides, for tests.
  final List<Override> overrides;

  @override
  State<SessionScope> createState() => _SessionScopeState();
}

class _SessionScopeState extends State<SessionScope> {
  Shopkeeper? _user;
  StreamSubscription<Shopkeeper?>? _subscription;

  @override
  void initState() {
    super.initState();
    _user = widget.auth?.currentUser;
    _subscription = widget.auth?.userChanges.listen(
      _onUserChanged,
      // For example, the session couldn't be refreshed while offline.
      onError: (Object e) => debugPrint('Auth: $e'),
    );
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  void _onUserChanged(Shopkeeper? user) {
    // Token refreshes also emit; only a different account matters.
    if (user?.id != _user?.id) setState(() => _user = user);
  }

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      key: ValueKey(_user?.id),
      overrides: [
        authRepositoryProvider.overrideWithValue(widget.auth),
        currentUserProvider.overrideWithValue(_user),
        ...widget.overrides,
      ],
      child: widget.child,
    );
  }
}
