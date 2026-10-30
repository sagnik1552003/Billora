import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../object_detection/data/detection_repository.dart';
import '../data/inventory_repository.dart';
import '../domain/inventory_item.dart';

/// Owns the inventory list. Shared by the inventory tab, the dashboard
/// count, and billing (which matches detections against it), so it is kept
/// alive rather than auto-disposed.
class InventoryController extends AsyncNotifier<List<InventoryItem>> {
  InventoryRepository get _repo => ref.read(inventoryRepositoryProvider);

  @override
  Future<List<InventoryItem>> build() =>
      ref.watch(inventoryRepositoryProvider).fetchAll();

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_repo.fetchAll);
    if (state case AsyncError(:final error)) throw error;
  }

  Future<InventoryItem> addItem(InventoryItem item) async {
    _ensureUniqueName(item);
    final saved = await _repo.add(item);
    final current = state.valueOrNull ?? const [];
    state = AsyncData([...current, saved]);
    return saved;
  }

  Future<void> updateItem(InventoryItem item) async {
    _ensureUniqueName(item);
    final current = state.valueOrNull ?? const [];
    final previous = current.where((i) => i.id == item.id).firstOrNull;
    state = AsyncData([for (final i in current) i.id == item.id ? item : i]);
    try {
      await _repo.update(item);
    } catch (_) {
      if (previous != null) _replaceById(previous);
      rethrow;
    }
  }

  /// Optimistic delete: the row disappears immediately and comes back in
  /// place if the write fails.
  Future<void> deleteItem(InventoryItem item) async {
    final id = item.id;
    if (id == null) return;
    final current = state.valueOrNull ?? const [];
    final index = current.indexWhere((i) => i.id == id);
    state = AsyncData([...current]..removeWhere((i) => i.id == id));
    try {
      await _repo.delete(id);
    } catch (_) {
      final now = [...?state.valueOrNull];
      now.insert(index.clamp(0, now.length), item);
      state = AsyncData(now);
      rethrow;
    }
  }

  void _replaceById(InventoryItem item) {
    final current = state.valueOrNull ?? const [];
    state = AsyncData([for (final i in current) i.id == item.id ? item : i]);
  }

  /// Billing matches detections by normalised name, so two items with the
  /// same normalised name would make matching ambiguous.
  void _ensureUniqueName(InventoryItem item) {
    final clash = (state.valueOrNull ?? const [])
        .any((i) => i.id != item.id && i.matchKey == item.matchKey);
    if (clash) {
      throw ValidationException(
          '"${item.name}" is already in your inventory. Edit the existing item instead.');
    }
  }
}

final inventoryControllerProvider =
    AsyncNotifierProvider<InventoryController, List<InventoryItem>>(
        InventoryController.new);

/// Names the detection model can recognise, for the item-name autocomplete.
/// Read-only reference data: a plain [FutureProvider] is enough. Comes from
/// the detection server, so it's unavailable (null) while that's offline.
final productCatalogProvider = FutureProvider<List<String>>(
  (ref) => ref.watch(detectionRepositoryProvider).fetchCatalog(),
);
