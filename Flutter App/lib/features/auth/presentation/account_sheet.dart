import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/glass/glass_overlays.dart';
import '../data/auth_repository.dart';

/// Who is signed in, and signing out.
Future<void> showAccountSheet(BuildContext context) => showGlassSheet<void>(
    context: context, builder: (_) => const _AccountSheet());

class _AccountSheet extends ConsumerStatefulWidget {
  const _AccountSheet();

  @override
  ConsumerState<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends ConsumerState<_AccountSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _signOut() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // On success `SessionScope` replaces the whole app, this sheet included.
      await ref.read(authRepositoryProvider)?.signOut();
    } catch (e) {
      if (mounted) setState(() => _error = messageFor(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Account', style: context.text.headlineSmall),
        const SizedBox(height: Space.s),
        Text(ref.watch(currentUserProvider)?.email ?? '',
            style: context.text.bodyLarge),
        const SizedBox(height: Space.xs),
        Text('Your khata and inventory are saved to this account.',
            style: context.text.bodyMedium
                ?.copyWith(color: context.palette.textMuted)),
        if (_error case final message?) ...[
          const SizedBox(height: Space.m),
          Text(message,
              style: context.text.bodyMedium
                  ?.copyWith(color: context.colors.error)),
        ],
        const SizedBox(height: Space.xl),
        OutlinedButton.icon(
          onPressed: _busy ? null : _signOut,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Sign out'),
        ),
      ],
    );
  }
}
