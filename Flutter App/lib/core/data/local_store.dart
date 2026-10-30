import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../errors/app_exception.dart';
import '../utils/json_reader.dart';

/// On-device storage (ADR-017). Everything the shop records lives in Hive
/// boxes on the phone; there is no account and no server copy.
///
/// Each record is stored as a JSON string under a string id. Strings keep the
/// boxes free of generated TypeAdapters, and the decoded maps have exactly
/// the `{id, details}` row shape the domain parsers already accept.
abstract final class LocalStore {
  static const customers = 'customers';
  static const inventory = 'inventory';

  /// App bookkeeping, e.g. whether the one-time Supabase import has run.
  static const meta = 'meta';

  /// Opens every box. Call once, after `Hive.initFlutter()` (or `Hive.init`
  /// in tests), before the first repository is read.
  static Future<void> open() => Future.wait([
        Hive.openBox<String>(customers),
        Hive.openBox<String>(inventory),
        Hive.openBox<String>(meta),
      ]);
}

final customersBoxProvider =
    Provider<Box<String>>((ref) => Hive.box<String>(LocalStore.customers));

final inventoryBoxProvider =
    Provider<Box<String>>((ref) => Hive.box<String>(LocalStore.inventory));

/// A typed view over one box: rows in, rows out.
class RecordBox {
  RecordBox(this._box);

  final Box<String> _box;
  static int _sequence = 0;

  /// `{id, details}` for every stored record, in key order (callers sort).
  List<Json> readAll() => [
        for (final key in _box.keys)
          {'id': key.toString(), 'details': _decode(_box.get(key))},
      ];

  /// Stores [details] under a fresh id and returns that id.
  Future<String> insert(Json details) async {
    final id = _newId();
    await guardStorage(() => _box.put(id, jsonEncode(details)));
    return id;
  }

  /// Stores [details] under a caller-chosen [id], overwriting any record
  /// already there. The Supabase import uses it so a re-run can't duplicate.
  Future<void> put(String id, Json details) =>
      guardStorage(() => _box.put(id, jsonEncode(details)));

  Future<void> replace(String id, Json details) {
    if (!_box.containsKey(id)) {
      throw const DataFormatException('That record no longer exists.');
    }
    return guardStorage(() => _box.put(id, jsonEncode(details)));
  }

  Future<void> delete(String id) => guardStorage(() => _box.delete(id));

  /// Time-ordered and unique within the process; ids never need to be
  /// coordinated with another device.
  static String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${(_sequence++).toRadixString(36)}';

  /// A corrupt value becomes an empty map, which the row parsers reject as
  /// a malformed row and skip, instead of failing the whole list.
  static Object? _decode(String? raw) {
    if (raw == null) return const <String, Object?>{};
    try {
      return jsonDecode(raw);
    } on FormatException {
      return const <String, Object?>{};
    }
  }
}

/// Translates Hive's errors (disk full, box closed) into an [AppException].
Future<T> guardStorage<T>(Future<T> Function() run) async {
  try {
    return await run();
  } on HiveError catch (e) {
    throw StorageException(cause: e);
  } catch (e) {
    throw mapCommonError(e);
  }
}
