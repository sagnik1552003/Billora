import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/config/app_config.dart';
import '../../../core/data/local_store.dart';
import '../../../core/data/supabase_table.dart';
import '../domain/customer.dart';

abstract interface class CustomerRepository {
  Future<List<Customer>> fetchAll();

  Future<void> add(Customer customer);

  /// Persists a new due for [customer] and returns the saved customer.
  Future<Customer> saveDue(Customer customer, double newDue);
}

/// Customers in the on-device `customers` box, stored as
/// `{name, surname, number, due}` (the same `details` shape as before).
class HiveCustomerRepository implements CustomerRepository {
  HiveCustomerRepository(this._records);

  final RecordBox _records;

  @override
  Future<List<Customer>> fetchAll() async =>
      parseCustomerRows(_records.readAll()).customers;

  @override
  Future<void> add(Customer customer) => _records.insert(customer.toDetails());

  @override
  Future<Customer> saveDue(Customer customer, double newDue) async {
    final id = customer.id;
    if (id == null) {
      throw StateError('Cannot update a customer that was never saved');
    }
    final updated = customer.copyWith(due: newDue);
    await _records.replace(id, updated.toDetails());
    return updated;
  }
}

/// The signed-in account's customers, in the Supabase `customers` table.
/// Same `details` shape as the Hive box.
class SupabaseCustomerRepository implements CustomerRepository {
  SupabaseCustomerRepository(this._table);

  final SupabaseTable _table;

  @override
  Future<List<Customer>> fetchAll() async =>
      parseCustomerRows(await _table.readAll()).customers;

  @override
  Future<void> add(Customer customer) => _table.insert(customer.toDetails());

  @override
  Future<Customer> saveDue(Customer customer, double newDue) async {
    final id = customer.id;
    if (id == null) {
      throw StateError('Cannot update a customer that was never saved');
    }
    final updated = customer.copyWith(due: newDue);
    await _table.replace(id, updated.toDetails());
    return updated;
  }
}

final customerRepositoryProvider = Provider<CustomerRepository>((ref) {
  if (ref.watch(appConfigProvider).hasSupabase) {
    return SupabaseCustomerRepository(
        SupabaseTable(ref.watch(supabaseClientProvider), 'customers'));
  }
  return HiveCustomerRepository(RecordBox(ref.watch(customersBoxProvider)));
});
