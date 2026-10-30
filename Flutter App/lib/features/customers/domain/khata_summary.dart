import 'package:flutter/foundation.dart';

import 'customer.dart';

/// Aggregate view of the khata used by the dashboard. Everything here is
/// derived from the customer list — the backend has no aggregate endpoint
/// and no transaction history, so nothing time-based can be shown honestly.
@immutable
class KhataSummary {
  const KhataSummary({
    required this.totalOutstanding,
    required this.customerCount,
    required this.debtorCount,
    required this.topDebtors,
  });

  factory KhataSummary.fromCustomers(List<Customer> customers, {int topN = 5}) {
    final debtors = customers.where((c) => c.hasDue).toList()
      ..sort((a, b) => b.due.compareTo(a.due));
    final total = debtors.fold<double>(0, (sum, c) => sum + c.due);
    return KhataSummary(
      totalOutstanding: roundMoney(total),
      customerCount: customers.length,
      debtorCount: debtors.length,
      topDebtors: List.unmodifiable(debtors.take(topN)),
    );
  }

  final double totalOutstanding;
  final int customerCount;
  final int debtorCount;

  /// Highest dues first.
  final List<Customer> topDebtors;

  int get settledCount => customerCount - debtorCount;

  double get averageDue =>
      debtorCount == 0 ? 0 : totalOutstanding / debtorCount;

  /// Share of the outstanding amount held by [topDebtors] (0–1). A high
  /// value means collection effort should focus on a few people.
  double get topDebtorShare {
    if (totalOutstanding <= 0) return 0;
    final top = topDebtors.fold<double>(0, (sum, c) => sum + c.due);
    return (top / totalOutstanding).clamp(0, 1);
  }
}
