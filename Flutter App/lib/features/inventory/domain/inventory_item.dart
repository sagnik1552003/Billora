import 'package:flutter/foundation.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/utils/json_reader.dart';

/// How an item is priced. The hackathon model encoded this implicitly as
/// "`price` is null ⇒ look at `variants`"; a sealed type makes the two
/// cases exhaustive so the compiler checks every `switch` on them.
sealed class Pricing {
  const Pricing();
}

/// One price per unit (a packet of biscuits).
final class FixedPrice extends Pricing {
  const FixedPrice(this.price);
  final double price;

  @override
  bool operator ==(Object other) => other is FixedPrice && other.price == price;
  @override
  int get hashCode => price.hashCode;
}

/// Sold by weight in fixed pack sizes (250 g / 500 g / 1 kg of rice).
final class WeightPricing extends Pricing {
  const WeightPricing(this.variants);
  final List<WeightVariant> variants;

  @override
  bool operator ==(Object other) =>
      other is WeightPricing && listEquals(other.variants, variants);
  @override
  int get hashCode => Object.hashAll(variants);
}

@immutable
class WeightVariant {
  const WeightVariant({required this.grams, required this.price});

  /// Stored under the legacy key `weight`, in grams.
  final double grams;
  final double price;

  factory WeightVariant.fromJson(Json json) => WeightVariant(
      grams: json.readDouble('weight'), price: json.readDouble('price'));

  Json toJson() => {'weight': grams, 'price': price};

  @override
  bool operator ==(Object other) =>
      other is WeightVariant && other.grams == grams && other.price == price;
  @override
  int get hashCode => Object.hash(grams, price);
}

/// A sellable price point shown in the cart ("each", "500 g", ...).
@immutable
class PriceOption {
  const PriceOption({required this.label, required this.price});
  final String label;
  final double price;
}

/// An inventory item.
///
/// Storage contract: a record in the on-device `inventory` box whose
/// `details` = `{name, subText, price?, variants?: [{weight, price}]}`.
@immutable
class InventoryItem {
  const InventoryItem({
    this.id,
    required this.name,
    required this.description,
    required this.pricing,
  });

  /// Null until the item has been saved (the store assigns it).
  final String? id;
  final String name;
  final String description;
  final Pricing pricing;

  factory InventoryItem.fromRow(Json row) {
    final details = row.readMap('details');
    final name = details.readString('name').trim();
    if (name.isEmpty) {
      throw const FormatException('Inventory row has an empty name');
    }
    final price = details.readDoubleOrNull('price');
    return InventoryItem(
      id: row['id']?.toString(),
      name: name,
      // `subText` is the key the app always wrote; dead code once used `subtext`.
      description: (details.readStringOrNull('subText') ??
              details.readStringOrNull('subtext') ??
              '')
          .trim(),
      pricing: price != null
          ? FixedPrice(price)
          : WeightPricing(details
              .readMapList('variants')
              .map(WeightVariant.fromJson)
              .toList()),
    );
  }

  Json toDetails() => {
        'name': name,
        'subText': description,
        'price': switch (pricing) {
          FixedPrice(:final price) => price,
          WeightPricing() => null,
        },
        if (pricing case WeightPricing(:final variants)
            when variants.isNotEmpty)
          'variants': variants.map((v) => v.toJson()).toList(),
      };

  /// Price points a cashier can choose from, smallest first.
  List<PriceOption> get priceOptions => switch (pricing) {
        FixedPrice(:final price) => [PriceOption(label: 'each', price: price)],
        WeightPricing(:final variants) => [
            for (final v in [
              ...variants
            ]..sort((a, b) => a.grams.compareTo(b.grams)))
              PriceOption(label: formatGrams(v.grams), price: v.price),
          ],
      };

  /// An item with no price can't be billed.
  bool get isSellable => priceOptions.isNotEmpty;

  /// Key used to match YOLO class names and catch duplicates.
  String get matchKey => normalizeProductName(name);

  String get priceSummary {
    final options = priceOptions;
    if (options.isEmpty) return 'No price set';
    if (options.length == 1) {
      final o = options.single;
      return o.label == 'each'
          ? formatRupees(o.price)
          : '${formatRupees(o.price)} · ${o.label}';
    }
    final prices = options.map((o) => o.price).toList()..sort();
    return '${options.length} sizes · ${formatRupees(prices.first)}–${formatRupees(prices.last)}';
  }

  InventoryItem copyWith({String? id}) => InventoryItem(
      id: id ?? this.id,
      name: name,
      description: description,
      pricing: pricing);

  @override
  bool operator ==(Object other) =>
      other is InventoryItem &&
      other.id == id &&
      other.name == name &&
      other.description == description &&
      other.pricing == pricing;

  @override
  int get hashCode => Object.hash(id, name, description, pricing);

  @override
  String toString() => 'InventoryItem($name)';
}

/// Lower-case alphanumerics only: `Butter_AmulLite`, `butter amullite` and
/// `Butter-AmulLite` all normalise to `butteramullite`. The YOLO model's
/// class names and the names shopkeepers type differ in exactly these ways.
String normalizeProductName(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

({List<InventoryItem> items, int skipped}) parseInventoryRows(List<Json> rows) {
  final items = <InventoryItem>[];
  var skipped = 0;
  for (final row in rows) {
    try {
      items.add(InventoryItem.fromRow(row));
    } on FormatException catch (e) {
      skipped++;
      debugPrint('Skipping malformed inventory row ${row['id']}: ${e.message}');
    }
  }
  return (items: items, skipped: skipped);
}
