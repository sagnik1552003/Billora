import 'package:flutter/foundation.dart';

import '../../customers/domain/customer.dart';
import 'cart.dart';

/// A completed sale charged to a customer's khata.
///
/// Held in memory only: the existing schema has no sales table, and adding
/// one is a backend change this refactor deliberately did not make
/// (decisions.md §6, "No sales history").
@immutable
class Bill {
  const Bill({
    required this.lines,
    required this.total,
    required this.customer,
    required this.previousDue,
    required this.createdAt,
  });

  final List<CartLine> lines;
  final double total;

  /// The customer *after* the charge (their new due).
  final Customer customer;
  final double previousDue;
  final DateTime createdAt;
}
