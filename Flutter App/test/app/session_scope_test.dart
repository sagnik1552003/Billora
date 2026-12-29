import 'package:billora/app/session_scope.dart';
import 'package:billora/features/auth/data/auth_repository.dart';
import 'package:billora/features/auth/domain/shopkeeper.dart';
import 'package:billora/features/billing/application/billing_controllers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

/// Shows who is signed in and how many items their cart has.
class _Probe extends ConsumerWidget {
  const _Probe();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider)?.email ?? 'nobody';
    final units = ref.watch(cartControllerProvider).unitCount;
    return Text('$user: $units', textDirection: TextDirection.ltr);
  }
}

void main() {
  const a = Shopkeeper(id: 'a', email: 'a@shop.in');
  const b = Shopkeeper(id: 'b', email: 'b@shop.in');

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(_Probe)));

  testWidgets('one account never sees state left by another', (tester) async {
    final auth = FakeAuthRepository(currentUser: a);
    await tester.pumpWidget(SessionScope(auth: auth, child: const _Probe()));
    containerOf(tester).read(cartControllerProvider.notifier).add(parleG);
    await tester.pump();
    expect(find.text('a@shop.in: 1'), findsOneWidget);

    auth.setUser(null);
    await tester.pump();
    await tester.pump();
    expect(find.text('nobody: 0'), findsOneWidget);

    auth.setUser(b);
    await tester.pump();
    await tester.pump();
    expect(find.text('b@shop.in: 0'), findsOneWidget);
  });

  testWidgets('a token refresh for the same account keeps its state',
      (tester) async {
    final auth = FakeAuthRepository(currentUser: a);
    await tester.pumpWidget(SessionScope(auth: auth, child: const _Probe()));
    containerOf(tester).read(cartControllerProvider.notifier).add(parleG);
    auth.setUser(const Shopkeeper(id: 'a', email: 'a@shop.in'));
    await tester.pump();
    await tester.pump();
    expect(find.text('a@shop.in: 1'), findsOneWidget);
  });
}
