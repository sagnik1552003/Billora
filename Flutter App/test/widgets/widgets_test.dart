import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:billora/core/errors/app_exception.dart';
import 'package:billora/core/widgets/glass/glass_surface.dart';
import 'package:billora/core/widgets/state_views.dart';
import 'package:billora/features/billing/domain/cart.dart';
import 'package:billora/features/billing/presentation/widgets/cart_line_tile.dart';
import 'package:billora/features/customers/data/customer_repository.dart';
import 'package:billora/features/customers/presentation/customers_screen.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

void main() {
  group('GlassSurface', () {
    testWidgets('blurs only when asked (performance rule)', (tester) async {
      await tester.pumpApp(
        const Column(
          children: [
            GlassSurface(child: Text('card')),
            GlassSurface(blur: true, child: Text('chrome')),
          ],
        ),
      );
      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    testWidgets('drops translucency and blur in high-contrast mode',
        (tester) async {
      await tester.pumpApp(
          const GlassSurface(blur: true, child: Text('chrome')),
          highContrast: true);
      expect(find.byType(BackdropFilter), findsNothing);
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
                of: find.byType(GlassSurface),
                matching: find.byType(DecoratedBox))
            .last,
      );
      final color = (box.decoration as BoxDecoration).color!;
      expect(color.alpha, 255);
    });
  });

  group('ErrorState', () {
    testWidgets('offers retry for retryable errors', (tester) async {
      var retried = false;
      await tester.pumpApp(ErrorState(
          error: const NetworkException(), onRetry: () => retried = true));
      expect(find.text('You\'re offline'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      expect(retried, isTrue);
    });

    testWidgets('hides retry when retrying can\'t help', (tester) async {
      await tester.pumpApp(ErrorState(
          error: const ValidationException('Bad input'), onRetry: () {}));
      expect(find.text('Bad input'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });
  });

  group('CartLineTile', () {
    final line = Cart.fromDetections(const {'Basmati Rice': 2}, const [rice])
        .lines
        .single;

    testWidgets('shows pack sizes, quantity and line total; wires callbacks',
        (tester) async {
      final calls = <String>[];
      await tester.pumpApp(
        CartLineTile(
          line: line,
          onIncrement: () => calls.add('+'),
          onDecrement: () => calls.add('-'),
          onRemove: () => calls.add('x'),
          onSelectOption: (i) => calls.add('opt$i'),
        ),
      );

      expect(find.text('500 g'), findsOneWidget);
      expect(find.text('1 kg'), findsOneWidget);
      expect(find.text('₹130'), findsOneWidget); // 2 × ₹65

      await tester.tap(find.byTooltip('One more Basmati Rice'));
      await tester.tap(find.byTooltip('One less Basmati Rice'));
      await tester.tap(find.text('1 kg'));
      await tester.tap(find.byTooltip('Remove Basmati Rice'));
      expect(calls, ['+', '-', 'opt1', 'x']);
    });

    testWidgets('decrement is disabled at quantity 1', (tester) async {
      await tester.pumpApp(
        CartLineTile(
          line: line.copyWith(quantity: 1),
          onIncrement: () {},
          onDecrement: () => fail('should be disabled'),
          onRemove: () {},
          onSelectOption: (_) {},
        ),
      );
      final button = tester.widget<IconButton>(
        find.ancestor(
            of: find.byIcon(Icons.remove_rounded),
            matching: find.byType(IconButton)),
      );
      expect(button.onPressed, isNull);
    });
  });

  group('CustomersScreen', () {
    testWidgets('loading skeleton → list sorted by highest due',
        (tester) async {
      final repo = FakeCustomerRepository([bharat, chetan, asha])
        ..fetchGate = Completer<void>();
      await tester.pumpApp(
        const CustomersScreen(),
        overrides: [customerRepositoryProvider.overrideWithValue(repo)],
      );
      await tester.pump();
      expect(find.byType(SkeletonList), findsOneWidget);

      repo.fetchGate!.complete();
      await tester.pump();
      await tester.pump();

      expect(find.byType(SkeletonList), findsNothing);
      expect(find.text('₹1,550.50 outstanding'), findsOneWidget);
      final names = tester
          .widgetList<Text>(
              find.textContaining(RegExp(r'^(Asha|Bharat|Chetan) ')))
          .map((t) => t.data);
      expect(names, ['Asha Patel', 'Chetan Rao', 'Bharat Singh']);
    });

    testWidgets('search and filter are local UI state', (tester) async {
      await tester.pumpApp(
        const CustomersScreen(),
        overrides: [
          customerRepositoryProvider
              .overrideWithValue(FakeCustomerRepository([asha, bharat, chetan]))
        ],
      );
      await tester.pump();
      await tester.pump();

      await tester.tap(find.widgetWithText(ChoiceChip, 'Settled'));
      await tester.pump();
      expect(find.text('Bharat Singh'), findsOneWidget);
      expect(find.text('Asha Patel'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.enterText(find.byType(TextField), 'chet');
      await tester.pump();
      expect(find.text('Chetan Rao'), findsOneWidget);
      expect(find.text('Asha Patel'), findsNothing);
    });

    testWidgets('empty khata explains the next step', (tester) async {
      await tester.pumpApp(
        const CustomersScreen(),
        overrides: [
          customerRepositoryProvider.overrideWithValue(FakeCustomerRepository())
        ],
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Your khata is empty'), findsOneWidget);
      expect(find.text('Add first customer'), findsOneWidget);
    });

    testWidgets('first-load failure shows the error and retry refetches',
        (tester) async {
      final repo = FakeCustomerRepository([asha])
        ..failNextFetch = const NetworkException();
      await tester.pumpApp(
        const CustomersScreen(),
        overrides: [customerRepositoryProvider.overrideWithValue(repo)],
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('You\'re offline'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Asha Patel'), findsOneWidget);
      expect(repo.fetchCount, 2);
    });
  });
}
