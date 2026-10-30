import 'package:flutter/foundation.dart';

import '../../customers/domain/customer.dart' show roundMoney;
import '../../inventory/domain/inventory_item.dart';

/// One product in the bill.
@immutable
class CartLine {
  const CartLine({required this.item, this.quantity = 1, this.optionIndex = 0})
      : assert(quantity >= 1),
        assert(optionIndex >= 0);

  final InventoryItem item;
  final int quantity;

  /// Index into [InventoryItem.priceOptions] (pack size for weighed goods).
  final int optionIndex;

  PriceOption get option => item.priceOptions[optionIndex];
  double get unitPrice => option.price;
  double get total => roundMoney(unitPrice * quantity);

  /// Stable identity for list keys and merging.
  String get key => item.id ?? item.matchKey;

  CartLine copyWith({int? quantity, int? optionIndex}) => CartLine(
        item: item,
        quantity: quantity ?? this.quantity,
        optionIndex: optionIndex ?? this.optionIndex,
      );

  @override
  bool operator ==(Object other) =>
      other is CartLine &&
      other.item == item &&
      other.quantity == quantity &&
      other.optionIndex == optionIndex;

  @override
  int get hashCode => Object.hash(item, quantity, optionIndex);
}

/// The bill being built. Immutable: every operation returns a new [Cart],
/// so the controller can't leave it half-updated.
///
/// Replaces six index-aligned lists in the hackathon checkout screen whose
/// "remove item" had to be disabled because it desynchronised them.
@immutable
class Cart {
  const Cart({this.lines = const [], this.unmatchedLabels = const []});

  static const empty = Cart();

  /// Builds a cart from detector output. Labels are matched to inventory by
  /// normalised name (`Butter_AmulLite` ↔ `Butter AmulLite`). Anything that
  /// can't be billed is reported in [unmatchedLabels] rather than dropped
  /// silently, so the cashier knows to add it by hand.
  factory Cart.fromDetections(
      Map<String, int> detections, List<InventoryItem> inventory) {
    final byKey = {for (final item in inventory) item.matchKey: item};
    final lines = <CartLine>[];
    final unmatched = <String>[];
    for (final MapEntry(key: label, value: count) in detections.entries) {
      final item = byKey[normalizeProductName(label)];
      if (item == null || !item.isSellable || count < 1) {
        unmatched.add(label);
        continue;
      }
      final existing =
          lines.indexWhere((l) => l.key == CartLine(item: item).key);
      if (existing == -1) {
        lines.add(CartLine(item: item, quantity: count));
      } else {
        lines[existing] = lines[existing]
            .copyWith(quantity: lines[existing].quantity + count);
      }
    }
    unmatched.sort();
    return Cart(
        lines: List.unmodifiable(lines),
        unmatchedLabels: List.unmodifiable(unmatched));
  }

  final List<CartLine> lines;

  /// Detected class names with no sellable inventory match.
  final List<String> unmatchedLabels;

  bool get isEmpty => lines.isEmpty;
  int get unitCount => lines.fold(0, (sum, l) => sum + l.quantity);
  double get subtotal => roundMoney(lines.fold(0, (sum, l) => sum + l.total));

  /// Adds one unit of [item]; if it's already in the cart, bumps quantity.
  Cart add(InventoryItem item) {
    if (!item.isSellable) return this;
    final probe = CartLine(item: item);
    final index = lines.indexWhere((l) => l.key == probe.key);
    if (index != -1) return increment(index);
    return _with([...lines, probe]);
  }

  Cart increment(int index) =>
      _update(index, (l) => l.copyWith(quantity: l.quantity + 1));

  /// Never drops below 1 — removing a line is an explicit action.
  Cart decrement(int index) => _update(
      index, (l) => l.quantity > 1 ? l.copyWith(quantity: l.quantity - 1) : l);

  Cart setQuantity(int index, int quantity) =>
      _update(index, (l) => l.copyWith(quantity: quantity < 1 ? 1 : quantity));

  Cart selectOption(int index, int optionIndex) => _update(index, (l) {
        if (optionIndex < 0 || optionIndex >= l.item.priceOptions.length) {
          return l;
        }
        return l.copyWith(optionIndex: optionIndex);
      });

  Cart remove(int index) {
    if (index < 0 || index >= lines.length) return this;
    return _with([...lines]..removeAt(index));
  }

  Cart dismissUnmatched() => Cart(lines: lines);

  Cart _update(int index, CartLine Function(CartLine) change) {
    if (index < 0 || index >= lines.length) return this;
    final next = [...lines];
    next[index] = change(next[index]);
    return _with(next);
  }

  Cart _with(List<CartLine> next) =>
      Cart(lines: List.unmodifiable(next), unmatchedLabels: unmatchedLabels);

  @override
  bool operator ==(Object other) =>
      other is Cart &&
      listEquals(other.lines, lines) &&
      listEquals(other.unmatchedLabels, unmatchedLabels);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(lines), Object.hashAll(unmatchedLabels));
}
