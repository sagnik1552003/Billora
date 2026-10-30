import 'package:flutter/foundation.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/utils/json_reader.dart';

/// A khata customer.
///
/// Storage contract: a record in the on-device `customers` box whose
/// `details` = `{name, surname, number, due}` (the hackathon schema's shape).
@immutable
class Customer {
  const Customer({
    this.id,
    required this.firstName,
    required this.surname,
    required this.phone,
    required this.due,
  });

  /// Record id; null only for a customer that hasn't been saved yet.
  final String? id;
  final String firstName;
  final String surname;

  /// Stored as `+91XXXXXXXXXX`.
  final String phone;

  /// Amount the customer owes the shop, in rupees. Positive = owes.
  final double due;

  /// Parses one stored `{id, details}` row. Throws [FormatException] for rows without a
  /// name — those can't be shown or updated safely.
  factory Customer.fromRow(Json row) {
    final details = row.readMap('details');
    final name = details.readString('name').trim();
    if (name.isEmpty) {
      throw const FormatException('Customer row has an empty name');
    }
    return Customer(
      id: row['id']?.toString(),
      firstName: name,
      surname: details.readStringOrNull('surname')?.trim() ?? '',
      phone: details.readStringOrNull('number')?.trim() ?? '',
      due: roundMoney(details.readDoubleOrNull('due') ?? 0),
    );
  }

  Json toDetails() => {
        'name': firstName,
        'surname': surname,
        'number': phone,
        'due': due,
      };

  String get fullName => surname.isEmpty ? firstName : '$firstName $surname';
  String get initials => initialsOf(firstName, surname);

  /// Ignores sub-paisa floating point noise.
  bool get hasDue => due > 0.004;

  Customer copyWith({double? due}) => Customer(
        id: id,
        firstName: firstName,
        surname: surname,
        phone: phone,
        due: due == null ? this.due : roundMoney(due),
      );

  /// Same underlying record (by id, else by name for unsaved customers).
  bool isSameRecord(Customer other) => id != null && other.id != null
      ? id == other.id
      : firstName == other.firstName && surname == other.surname;

  @override
  bool operator ==(Object other) =>
      other is Customer &&
      other.id == id &&
      other.firstName == firstName &&
      other.surname == surname &&
      other.phone == phone &&
      other.due == due;

  @override
  int get hashCode => Object.hash(id, firstName, surname, phone, due);

  @override
  String toString() => 'Customer($fullName, due: $due)';
}

/// Rounds to whole paise so repeated +/- never accumulates float drift.
double roundMoney(double value) => (value * 100).roundToDouble() / 100;

/// Parses a result set, skipping malformed rows rather than failing the
/// whole screen. Returns the number skipped so callers can log it.
({List<Customer> customers, int skipped}) parseCustomerRows(List<Json> rows) {
  final customers = <Customer>[];
  var skipped = 0;
  for (final row in rows) {
    try {
      customers.add(Customer.fromRow(row));
    } on FormatException catch (e) {
      skipped++;
      debugPrint('Skipping malformed customer row ${row['id']}: ${e.message}');
    }
  }
  return (customers: customers, skipped: skipped);
}
