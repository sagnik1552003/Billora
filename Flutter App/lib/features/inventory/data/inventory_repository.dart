import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/app_config.dart';
import '../../../core/data/local_store.dart';
import '../../../core/data/supabase_table.dart';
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
}

/// The signed-in account's items, in the Supabase `inventory` table. Same
/// `details` shape as the Hive box.
class SupabaseInventoryRepository implements InventoryRepository {
  SupabaseInventoryRepository(this._table);

  final SupabaseTable _table;

  @override
  Future<List<InventoryItem>> fetchAll() async =>
      parseInventoryRows(await _table.readAll()).items;

  @override
  Future<InventoryItem> add(InventoryItem item) async {
    final id = await _table.insert(item.toDetails());
    return item.copyWith(id: id);
  }

  @override
  Future<void> update(InventoryItem item) =>
      _table.replace(_requireId(item.id), item.toDetails());

  @override
  Future<void> delete(String id) => _table.delete(id);
}

String _requireId(String? id) {
  if (id == null) {
    throw StateError('Cannot update an item that was never saved');
  }
  return id;
}

final inventoryRepositoryProvider = Provider<InventoryRepository>((ref) {
  if (ref.watch(appConfigProvider).hasSupabase) {
    return SupabaseInventoryRepository(
        SupabaseTable(ref.watch(supabaseClientProvider), 'inventory'));
  }
  return HiveInventoryRepository(RecordBox(ref.watch(inventoryBoxProvider)));
});
