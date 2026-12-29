import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../errors/app_exception.dart';
import '../utils/json_reader.dart';

/// Only read when Supabase is configured (`AppConfig.hasSupabase`).
final supabaseClientProvider =
    Provider<SupabaseClient>((ref) => Supabase.instance.client);

/// One cloud table of `{id, details}` rows (ADR-019) — the counterpart of
/// `RecordBox`, so the same domain parsers read both.
///
/// There's no owner filter here on purpose: the database fills in `owner_id`
/// and Row Level Security returns only the signed-in account's rows
/// (supabase/schema.sql).
class SupabaseTable {
  SupabaseTable(this._client, this._name);

  final SupabaseClient _client;
  final String _name;

  /// Supabase caps how many rows one request returns, so read in pages.
  static const _pageSize = 500;

  Future<List<Json>> readAll() => _guard(() async {
        final rows = <Json>[];
        while (true) {
          final page = await _client
              .from(_name)
              .select('id, details')
              .order('created_at', ascending: true)
              .order('id', ascending: true)
              .range(rows.length, rows.length + _pageSize - 1);
          rows.addAll(page);
          if (page.length < _pageSize) return rows;
        }
      });

  /// Stores [details] and returns the id the database assigned.
  Future<String> insert(Json details) => _guard(() async {
        final row = await _client
            .from(_name)
            .insert({'details': details})
            .select('id')
            .single();
        return row['id'].toString();
      });

  Future<void> replace(String id, Json details) => _guard(() async {
        final updated = await _client
            .from(_name)
            .update({'details': details})
            .eq('id', id)
            .select('id');
        if (updated.isEmpty) {
          throw const DataFormatException('That record no longer exists.');
        }
      });

  Future<void> delete(String id) => _guard(() async {
        await _client.from(_name).delete().eq('id', id);
      });

  static Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run().timeout(const Duration(seconds: 20));
    } catch (e) {
      throw mapCloudError(e);
    }
  }
}

/// Translates Supabase database errors into an [AppException].
AppException mapCloudError(Object error) {
  if (error is http.ClientException) return NetworkException(cause: error);
  if (error is! PostgrestException) return mapCommonError(error);
  return ServerException(
    switch (error.code) {
      // Unknown table: schema.sql hasn't been run in this project.
      '42P01' || 'PGRST205' =>
        'Billora\'s tables are missing. Run supabase/schema.sql in your '
            'Supabase project.',
      // Expired or invalid session.
      'PGRST301' || 'PGRST303' =>
        'Your session has expired. Sign out and sign in again.',
      _ => 'Couldn\'t reach your cloud data. Please try again.',
    },
    cause: error,
  );
}
