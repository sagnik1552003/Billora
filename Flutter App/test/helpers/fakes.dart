import 'dart:async';

import 'package:billora/core/errors/app_exception.dart';
import 'package:billora/features/auth/data/auth_repository.dart';
import 'package:billora/features/auth/domain/shopkeeper.dart';
import 'package:billora/features/customers/data/customer_repository.dart';
import 'package:billora/features/customers/domain/customer.dart';
import 'package:billora/features/inventory/data/inventory_repository.dart';
import 'package:billora/features/inventory/domain/inventory_item.dart';

/// Hand-written fakes for the repository interfaces. They're small enough
/// that a mocking library would add more ceremony than it removes, and they
/// behave like a tiny in-memory backend, so tests assert on outcomes rather
/// than on call sequences.

class FakeCustomerRepository implements CustomerRepository {
  FakeCustomerRepository([List<Customer> initial = const []])
      : customers = [...initial];

  List<Customer> customers;
  int fetchCount = 0;

  /// When set, the next call of the matching kind throws it once.
  AppException? failNextFetch;
  AppException? failNextSave;

  /// Lets a test hold a fetch "in flight" to observe the loading state.
  Completer<void>? fetchGate;

  @override
  Future<List<Customer>> fetchAll() async {
    fetchCount++;
    if (fetchGate != null) await fetchGate!.future;
    if (failNextFetch case final e?) {
      failNextFetch = null;
      throw e;
    }
    return List.unmodifiable(customers);
  }

  @override
  Future<void> add(Customer customer) async {
    customers = [
      ...customers,
      Customer(
        id: 'c${customers.length + 1}',
        firstName: customer.firstName,
        surname: customer.surname,
        phone: customer.phone,
        due: customer.due,
      ),
    ];
  }

  @override
  Future<Customer> saveDue(Customer customer, double newDue) async {
    if (failNextSave case final e?) {
      failNextSave = null;
      throw e;
    }
    final saved = customer.copyWith(due: newDue);
    customers = [
      for (final c in customers) c.isSameRecord(customer) ? saved : c
    ];
    return saved;
  }
}

class FakeInventoryRepository implements InventoryRepository {
  FakeInventoryRepository([List<InventoryItem> initial = const []])
      : items = [...initial];

  List<InventoryItem> items;
  AppException? failNextDelete;
  int _nextId = 100;

  @override
  Future<List<InventoryItem>> fetchAll() async => List.unmodifiable(items);

  @override
  Future<InventoryItem> add(InventoryItem item) async {
    final saved = item.copyWith(id: '${_nextId++}');
    items = [...items, saved];
    return saved;
  }

  @override
  Future<void> update(InventoryItem item) async {
    items = [for (final i in items) i.id == item.id ? item : i];
  }

  @override
  Future<void> delete(String id) async {
    if (failNextDelete case final e?) {
      failNextDelete = null;
      throw e;
    }
    items = items.where((i) => i.id != id).toList();
  }
}

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.currentUser, this.confirmsByEmail = false});

  @override
  Shopkeeper? currentUser;

  /// Mirrors the Supabase project setting "Confirm email".
  bool confirmsByEmail;
  AppException? failNext;
  final _changes = StreamController<Shopkeeper?>.broadcast();

  @override
  Stream<Shopkeeper?> get userChanges => _changes.stream;

  void setUser(Shopkeeper? user) {
    currentUser = user;
    _changes.add(user);
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    _throwIfAsked();
    setUser(Shopkeeper(id: email, email: email));
  }

  @override
  Future<bool> signUp({required String email, required String password}) async {
    _throwIfAsked();
    if (!confirmsByEmail) setUser(Shopkeeper(id: email, email: email));
    return !confirmsByEmail;
  }

  @override
  Future<void> signOut() async => setUser(null);

  void _throwIfAsked() {
    if (failNext case final e?) {
      failNext = null;
      throw e;
    }
  }
}

// ─── Sample data ────────────────────────────────────────────────────────────

const asha = Customer(
    id: '1',
    firstName: 'Asha',
    surname: 'Patel',
    phone: '+919876543210',
    due: 1200);
const bharat = Customer(
    id: '2',
    firstName: 'Bharat',
    surname: 'Singh',
    phone: '+919812345678',
    due: 0);
const chetan = Customer(
    id: '3',
    firstName: 'Chetan',
    surname: 'Rao',
    phone: '+919800000000',
    due: 350.5);

const parleG = InventoryItem(
    id: '10',
    name: 'Parle G',
    description: 'Biscuits',
    pricing: FixedPrice(10));
const amulButter = InventoryItem(
    id: '11',
    name: 'Butter AmulLite',
    description: '100 g',
    pricing: FixedPrice(56));
const rice = InventoryItem(
  id: '12',
  name: 'Basmati Rice',
  description: 'Loose',
  pricing: WeightPricing([
    WeightVariant(grams: 1000, price: 120),
    WeightVariant(grams: 500, price: 65),
  ]),
);
const unpriced = InventoryItem(
    id: '13', name: 'Mystery', description: '', pricing: WeightPricing([]));
