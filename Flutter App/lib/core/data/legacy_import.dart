import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../../features/customers/domain/customer.dart';
import '../../features/inventory/domain/inventory_item.dart';
import '../utils/json_reader.dart';
import 'local_store.dart';

/// One-time import of the customers and items that lived in Supabase before
/// ADR-017.
///
/// Each asset is a JSON array of rows as Supabase returns them:
/// `[{"id": 1, "details": {...}}, ...]` (`details` may also be a JSON string,
/// as CSV-to-JSON conversions produce). Missing assets are fine — most
/// installs have none — and the import runs again on the next launch until
/// at least one file has been imported.
abstract final class LegacyImport {
  static const customersAsset = 'assets/seed/customerpage.json';
  static const inventoryAsset = 'assets/seed/newitems.json';
  static const _doneKey = 'supabase_import_done';

  /// Imports once, then never again (so customers deleted later stay
  /// deleted). [loadAsset] returns null when an asset doesn't exist.
  static Future<({int customers, int items})?> runOnce({
    required Box<String> meta,
    required RecordBox customers,
    required RecordBox inventory,
    required Future<String?> Function(String path) loadAsset,
  }) async {
    if (meta.containsKey(_doneKey)) return null;

    final customerRows = _rows(await loadAsset(customersAsset));
    final itemRows = _rows(await loadAsset(inventoryAsset));
    if (customerRows == null && itemRows == null) return null;

    final c = await _import(customerRows, customers, Customer.fromRow);
    final i = await _import(itemRows, inventory, InventoryItem.fromRow);
    // Written last: if the app dies mid-import, the next launch redoes it,
    // and the fixed `sb-<id>` keys make that a harmless overwrite.
    await meta.put(_doneKey, DateTime.now().toIso8601String());
    debugPrint('Supabase import: $c customers, $i items');
    return (customers: c, items: i);
  }

  static List<Json>? _rows(String? raw) {
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('Expected a JSON array of rows');
    }
    return [
      for (final row in decoded)
        if (row is Map) row.cast<String, Object?>(),
    ];
  }

  /// Validates each row with the domain parser and stores the valid ones
  /// under `sb-<supabase id>`. Returns how many were stored.
  static Future<int> _import(List<Json>? rows, RecordBox target,
      Object Function(Json row) validate) async {
    var count = 0;
    for (final (index, row) in (rows ?? const <Json>[]).indexed) {
      final Json details;
      try {
        final raw = row['details'];
        final decoded = raw is String ? jsonDecode(raw) : raw;
        // fromRow throws for anything that isn't a usable `details` map.
        validate({'id': row['id'], 'details': decoded});
        details = (decoded as Map).cast<String, Object?>();
      } on FormatException catch (e) {
        debugPrint('Import: skipping row ${row['id']}: ${e.message}');
        continue;
      }
      final id = row['id'];
      await target.put(id == null ? 'sb-row$index' : 'sb-$id', details);
      count++;
    }
    return count;
  }
}
