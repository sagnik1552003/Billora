import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../data/customer_repository.dart';
import '../domain/customer.dart';
import '../domain/khata_summary.dart';

/// Owns the customer list for the whole app.
///
/// Kept alive (not auto-disposed) on purpose: the dashboard, the khata tab
/// and the checkout customer picker all read it, so it's fetched once and a
/// bill charged in checkout is reflected everywhere immediately.
class CustomersController extends AsyncNotifier<List<Customer>> {
  CustomerRepository get _repo => ref.read(customerRepositoryProvider);

  @override
  Future<List<Customer>> build() =>
      ref.watch(customerRepositoryProvider).fetchAll();

  /// Pull-to-refresh. Riverpod keeps the previous list inside the
  /// loading/error states, so the screen stays populated; a failed refresh
  /// is rethrown so the caller can show a snackbar over the stale data.
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_repo.fetchAll);
    if (state case AsyncError(:final error)) throw error;
  }

  Future<void> addCustomer(Customer customer) async {
    final existing = state.valueOrNull ?? const [];
    final duplicate = existing.any(
      (c) =>
          c.firstName.toLowerCase() == customer.firstName.toLowerCase() &&
          c.surname.toLowerCase() == customer.surname.toLowerCase(),
    );
    if (duplicate) {
      // Rows were historically matched by name + surname, so a duplicate
      // would make future due updates ambiguous.
      throw ValidationException(
          '${customer.fullName} is already in your khata.');
    }
    await _repo.add(customer);
    // Refetch rather than append: the store assigns the record id.
    await refresh();
  }

  /// Customer pays back part or all of their due.
  Future<Customer> recordPayment(Customer customer, double amount) async {
    if (amount <= 0) {
      throw const ValidationException('Enter an amount greater than zero.');
    }
    if (amount > customer.due + 0.004) {
      throw const ValidationException(
          'Payment can\'t be more than the outstanding due.');
    }
    return _changeDue(customer, customer.due - amount);
  }

  /// Goods given on credit (manually, or a bill charged from checkout).
  Future<Customer> addToKhata(Customer customer, double amount) async {
    if (amount <= 0) {
      throw const ValidationException('Enter an amount greater than zero.');
    }
    return _changeDue(customer, customer.due + amount);
  }

  /// Optimistic update: the new due shows instantly, and only this
  /// customer is rolled back if the write fails.
  Future<Customer> _changeDue(Customer customer, double newDue) async {
    final optimistic = customer.copyWith(due: newDue);
    _replace(customer, optimistic);
    try {
      final saved = await _repo.saveDue(customer, newDue);
      _replace(optimistic, saved);
      return saved;
    } catch (_) {
      _replace(optimistic, customer);
      rethrow;
    }
  }

  void _replace(Customer target, Customer replacement) {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData([
      for (final c in current) c.isSameRecord(target) ? replacement : c,
    ]);
  }
}

final customersControllerProvider =
    AsyncNotifierProvider<CustomersController, List<Customer>>(
        CustomersController.new);

/// Derived, never stored: recomputed only when the customer list changes.
final khataSummaryProvider = Provider<AsyncValue<KhataSummary>>(
  (ref) => ref
      .watch(customersControllerProvider)
      .whenData(KhataSummary.fromCustomers),
);
