import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/local_store.dart';
import '../domain/inventory_item.dart';

abstract interface class InventoryRepository {
  Future<List<InventoryItem>> fetchAll();

  /// Inserts and returns the item with its assigned id.
  Future<InventoryItem> add(InventoryItem item);

  Future<void> update(InventoryItem item);

  Future<void> delete(String id);
}

/// Items in the on-device `inventory` box, stored as
/// `{name, subText, price?, variants?}` (the same `details` shape as before).
class HiveInventoryRepository implements InventoryRepository {
  HiveInventoryRepository(this._records);

  final RecordBox _records;

  @override
  Future<List<InventoryItem>> fetchAll() async =>
      parseInventoryRows(_records.readAll()).items;

  @override
  Future<InventoryItem> add(InventoryItem item) async {
    final id = await _records.insert(item.toDetails());
    return item.copyWith(id: id);
  }

  @override
  Future<void> update(InventoryItem item) =>
      _records.replace(_requireId(item.id), item.toDetails());

  @override
  Future<void> delete(String id) => _records.delete(id);

  static String _requireId(String? id) {
    if (id == null) {
      throw StateError('Cannot update an item that was never saved');
    }
    return id;
  }
}

final inventoryRepositoryProvider = Provider<InventoryRepository>(
  (ref) => HiveInventoryRepository(RecordBox(ref.watch(inventoryBoxProvider))),
);
