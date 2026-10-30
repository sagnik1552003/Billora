import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:billora/core/data/legacy_import.dart';
import 'package:billora/core/data/local_store.dart';
import 'package:billora/features/customers/data/customer_repository.dart';
import 'package:billora/features/inventory/data/inventory_repository.dart';
import 'package:billora/features/inventory/domain/inventory_item.dart';

/// The one-time import of rows exported from the old Supabase tables.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('billora_import_');
    Hive.init(dir.path);
    await LocalStore.open();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  RecordBox box(String name) => RecordBox(Hive.box<String>(name));

  Future<({int customers, int items})?> run(Map<String, String> assets) =>
      LegacyImport.runOnce(
        meta: Hive.box<String>(LocalStore.meta),
        customers: box(LocalStore.customers),
        inventory: box(LocalStore.inventory),
        loadAsset: (path) async => assets[path],
      );

  final customerRows = jsonEncode([
    {
      'id': 1,
      'details': {'name': 'Asha', 'surname': 'Patel', 'number': '+919876543210', 'due': 1200}
    },
    // A CSV → JSON conversion leaves `details` as a string.
    {'id': 2, 'details': '{"name":"Bharat","surname":"Singh","number":"","due":"0"}'},
    {'id': 3, 'details': {'name': ''}}, // malformed: skipped
    {'id': 4, 'details': '{not json'}, // malformed: skipped
  ]);
  final itemRows = jsonEncode([
    {
      'id': 10,
      'details': {
        'name': 'Basmati Rice',
        'subText': 'Loose',
        'price': null,
        'variants': [
          {'weight': 500, 'price': 65},
          {'weight': 1000, 'price': 120}
        ]
      }
    },
  ]);

  test('imports valid rows from both exports, skipping malformed ones',
      () async {
    final result = await run({
      LegacyImport.customersAsset: customerRows,
      LegacyImport.inventoryAsset: itemRows,
    });
    expect(result, (customers: 2, items: 1));

    final customers =
        await HiveCustomerRepository(box(LocalStore.customers)).fetchAll();
    expect(customers.map((c) => c.fullName), ['Asha Patel', 'Bharat Singh']);
    expect(customers.first.due, 1200);
    expect(customers.first.id, 'sb-1');

    final items =
        await HiveInventoryRepository(box(LocalStore.inventory)).fetchAll();
    expect(items.single.priceOptions.map((o) => o.price), [65, 120]);
    expect(items.single.pricing, isA<WeightPricing>());
  });

  test('runs only once, so later deletions are not undone', () async {
    final assets = {LegacyImport.customersAsset: customerRows};
    await run(assets);
    await box(LocalStore.customers).delete('sb-1');

    expect(await run(assets), isNull);
    expect(box(LocalStore.customers).readAll(), hasLength(1));
  });

  test('with no exports bundled it does nothing and tries again next launch',
      () async {
    expect(await run({}), isNull);
    expect(box(LocalStore.customers).readAll(), isEmpty);

    final result = await run({LegacyImport.customersAsset: customerRows});
    expect(result?.customers, 2);
  });
}
