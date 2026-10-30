import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:billora/core/errors/app_exception.dart';
import 'package:billora/features/inventory/application/inventory_controller.dart';
import 'package:billora/features/inventory/data/inventory_repository.dart';
import 'package:billora/features/inventory/domain/inventory_item.dart';

import '../../helpers/fakes.dart';

void main() {
  group('InventoryItem.fromRow', () {
    test('fixed-price row', () {
      final item = InventoryItem.fromRow(const {
        'id': 5,
        'details': {'name': 'Parle G', 'subText': 'Biscuits', 'price': 10},
      });
      expect(item.id, '5');
      expect(item.pricing, const FixedPrice(10));
      expect(item.priceSummary, '₹10');
    });

    test('variant row with numeric-string prices and legacy `subtext` key', () {
      final item = InventoryItem.fromRow(const {
        'id': 6,
        'details': {
          'name': 'Rice',
          'subtext': 'Loose',
          'price': null,
          'variants': [
            {'weight': 1000, 'price': '120'},
            {'weight': 500.0, 'price': 65},
          ],
        },
      });
      expect(item.description, 'Loose');
      expect(item.pricing, isA<WeightPricing>());
      // Options are sorted smallest pack first.
      expect(item.priceOptions.map((o) => o.label), ['500 g', '1 kg']);
      expect(item.priceSummary, '2 sizes · ₹65–₹120');
    });

    test('item with neither price nor variants is not sellable', () {
      final item = InventoryItem.fromRow(const {
        'id': 1,
        'details': {'name': 'X'}
      });
      expect(item.isSellable, isFalse);
      expect(item.priceSummary, 'No price set');
    });

    test(
        'malformed variants raise a FormatException (row is skipped by the parser)',
        () {
      final result = parseInventoryRows([
        {
          'id': 1,
          'details': {'name': 'Ok', 'price': 1}
        },
        {
          'id': 2,
          'details': {'name': 'Bad', 'variants': 'nope'}
        },
      ]);
      expect(result.items.single.name, 'Ok');
      expect(result.skipped, 1);
    });
  });

  group('toDetails keeps the legacy JSONB shape', () {
    test('fixed price writes price and no variants', () {
      expect(parleG.toDetails(),
          {'name': 'Parle G', 'subText': 'Biscuits', 'price': 10.0});
    });

    test('weighted item writes price: null and variants with `weight` key', () {
      expect(rice.toDetails(), {
        'name': 'Basmati Rice',
        'subText': 'Loose',
        'price': null,
        'variants': [
          {'weight': 1000.0, 'price': 120.0},
          {'weight': 500.0, 'price': 65.0},
        ],
      });
    });

    test('round-trips through fromRow', () {
      final again =
          InventoryItem.fromRow({'id': rice.id, 'details': rice.toDetails()});
      expect(again, rice);
    });
  });

  test('normalizeProductName bridges YOLO class names and typed names', () {
    expect(normalizeProductName('Butter_AmulLite'),
        normalizeProductName('butter amullite'));
    expect(normalizeProductName('Cerelac_Wheat_Nestle'), 'cerelacwheatnestle');
  });

  group('InventoryController', () {
    late FakeInventoryRepository repo;
    late ProviderContainer container;

    setUp(() {
      repo = FakeInventoryRepository([parleG, rice]);
      container = ProviderContainer(
        overrides: [
          inventoryRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);
    });

    InventoryController controller() =>
        container.read(inventoryControllerProvider.notifier);

    test('addItem stores the store-assigned id (old bug: fake timestamp id)',
        () async {
      await container.read(inventoryControllerProvider.future);
      final saved = await controller().addItem(
        const InventoryItem(
            name: 'Tata Salt', description: '1 kg', pricing: FixedPrice(28)),
      );
      expect(saved.id, isNotNull);
      expect(container.read(inventoryControllerProvider).requireValue.last.id,
          saved.id);
    });

    test('rejects names that collide after normalisation', () async {
      await container.read(inventoryControllerProvider.future);
      const clash = InventoryItem(
          name: 'parle-g', description: '', pricing: FixedPrice(5));
      await expectLater(
          controller().addItem(clash), throwsA(isA<ValidationException>()));
    });

    test('allows saving an item under its own name', () async {
      await container.read(inventoryControllerProvider.future);
      const edited = InventoryItem(
          id: '10',
          name: 'Parle G',
          description: 'Family pack',
          pricing: FixedPrice(30));
      await controller().updateItem(edited);
      expect(repo.items.firstWhere((i) => i.id == '10').description,
          'Family pack');
    });

    test('optimistic delete restores the item in place when the server refuses',
        () async {
      await container.read(inventoryControllerProvider.future);
      repo.failNextDelete = const ServerException('nope');

      final pending = controller().deleteItem(parleG);
      expect(container.read(inventoryControllerProvider).requireValue, [rice]);

      await expectLater(pending, throwsA(isA<ServerException>()));
      expect(container.read(inventoryControllerProvider).requireValue,
          [parleG, rice]);
    });
  });
}
