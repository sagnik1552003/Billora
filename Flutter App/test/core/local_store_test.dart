import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:billora/core/data/local_store.dart';
import 'package:billora/features/customers/data/customer_repository.dart';
import 'package:billora/features/inventory/data/inventory_repository.dart';
import 'package:billora/features/inventory/domain/inventory_item.dart';

import '../helpers/fakes.dart';

/// Runs the real Hive repositories against boxes in a temp directory, so
/// the on-device storage contract is pinned without a phone.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('billora_hive_');
    Hive.init(dir.path);
    await LocalStore.open();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  HiveCustomerRepository customers() =>
      HiveCustomerRepository(RecordBox(Hive.box<String>(LocalStore.customers)));
  HiveInventoryRepository inventory() =>
      HiveInventoryRepository(RecordBox(Hive.box<String>(LocalStore.inventory)));

  test('customers round-trip and a due change is persisted', () async {
    final repo = customers();
    await repo.add(asha);
    await repo.add(bharat);

    final stored = await repo.fetchAll();
    expect(stored.map((c) => c.fullName), ['Asha Patel', 'Bharat Singh']);
    expect(stored.every((c) => c.id != null), isTrue);

    final saved = await repo.saveDue(stored.first, 1500);
    expect(saved.due, 1500);

    // Survives closing and reopening the box (i.e. an app restart).
    await Hive.close();
    await LocalStore.open();
    final reloaded = await customers().fetchAll();
    expect(reloaded.first.due, 1500);
    expect(reloaded.first.id, stored.first.id);
  });

  test('inventory add assigns an id; update, delete and weight pricing work',
      () async {
    final repo = inventory();
    final saved = await repo.add(rice.copyWithoutId());
    expect(saved.id, isNotNull);
    expect((await repo.fetchAll()).single, saved,
        reason: 'variants survive JSON encoding');

    final renamed = InventoryItem(
        id: saved.id,
        name: 'Kolam Rice',
        description: saved.description,
        pricing: saved.pricing);
    await repo.update(renamed);
    expect((await repo.fetchAll()).single.name, 'Kolam Rice');

    await repo.delete(saved.id!);
    expect(await repo.fetchAll(), isEmpty);
  });

  test('a corrupt record is skipped instead of failing the whole list',
      () async {
    await Hive.box<String>(LocalStore.inventory).put('bad', '{not json');
    await inventory().add(parleG.copyWithoutId());
    expect((await inventory().fetchAll()).map((i) => i.name), ['Parle G']);
  });
}

extension on InventoryItem {
  InventoryItem copyWithoutId() => InventoryItem(
      name: name, description: description, pricing: pricing);
}
