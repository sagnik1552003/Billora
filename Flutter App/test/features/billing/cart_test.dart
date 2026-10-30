import 'package:flutter_test/flutter_test.dart';
import 'package:billora/features/billing/domain/cart.dart';
import 'package:billora/features/inventory/domain/inventory_item.dart';

import '../../helpers/fakes.dart';

void main() {
  final inventory = [parleG, amulButter, rice, unpriced];

  group('Cart.fromDetections', () {
    test('matches YOLO class names to inventory regardless of case/underscores',
        () {
      // The hackathon code lower-cased detections but not inventory keys, so
      // "Parle G" never matched "parle g".
      final cart = Cart.fromDetections(
          const {'parle g': 3, 'Butter_AmulLite': 1}, inventory);
      expect(cart.lines.map((l) => (l.item.name, l.quantity)),
          [('Parle G', 3), ('Butter AmulLite', 1)]);
      expect(cart.unmatchedLabels, isEmpty);
      expect(cart.subtotal, 3 * 10 + 56);
    });

    test(
        'reports unknown and unpriced labels instead of dropping them silently',
        () {
      final cart = Cart.fromDetections(
          const {'Bingo': 2, 'Mystery': 1, 'Parle G': 1}, inventory);
      expect(cart.lines, hasLength(1));
      expect(cart.unmatchedLabels, ['Bingo', 'Mystery']);
    });

    test('merges labels that normalise to the same item', () {
      final cart =
          Cart.fromDetections(const {'Parle_G': 2, 'parle g': 1}, inventory);
      expect(cart.lines.single.quantity, 3);
    });

    test('weighted items start on the smallest pack', () {
      final cart = Cart.fromDetections(const {'Basmati Rice': 1}, inventory);
      expect(cart.lines.single.option.label, '500 g');
      expect(cart.subtotal, 65);
    });
  });

  group('cart operations are immutable and bounded', () {
    final base =
        Cart.fromDetections(const {'Parle G': 2, 'Basmati Rice': 1}, inventory);

    test('increment / decrement never goes below 1', () {
      final once = base.increment(0);
      expect(once.lines[0].quantity, 3);
      expect(base.lines[0].quantity, 2, reason: 'original unchanged');
      final floor = base.decrement(0).decrement(0).decrement(0);
      expect(floor.lines[0].quantity, 1);
    });

    test('selectOption changes the price; out-of-range is ignored', () {
      final kg = base.selectOption(1, 1);
      expect(kg.lines[1].option.label, '1 kg');
      expect(kg.subtotal, 2 * 10 + 120);
      expect(base.selectOption(1, 9), base);
    });

    test('remove works at any index (was disabled in the old checkout)', () {
      final removed = base.remove(0);
      expect(removed.lines.single.item, rice);
      expect(base.remove(5), base);
    });

    test('add bumps an existing line or appends a new one; ignores unsellable',
        () {
      expect(base.add(parleG).lines[0].quantity, 3);
      expect(base.add(amulButter).lines.last.item, amulButter);
      expect(base.add(unpriced), base);
    });

    test('subtotal is rounded to paise (no 0.30000000000000004)', () {
      const tenPaise = InventoryItem(
          id: 'x', name: 'Toffee', description: '', pricing: FixedPrice(0.1));
      final cart = Cart.empty.add(tenPaise).add(tenPaise).add(tenPaise);
      expect(cart.subtotal, 0.3);
      expect(Cart.empty.subtotal, 0);
      expect(Cart.empty.isEmpty, isTrue);
    });
  });
}
