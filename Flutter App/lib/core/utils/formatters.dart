/// Formatting used across features. Pure functions, unit-tested.
///
/// Written by hand rather than pulling in `intl`: Billora needs exactly two
/// formats (Indian-grouped rupees and grams), and `intl` would add a
/// dependency whose version is pinned by `flutter_localizations`.
library;

/// Formats an amount with Indian digit grouping: `₹1,23,456.50`.
///
/// Paise are shown only when non-zero unless [alwaysShowPaise] is set, so
/// whole-rupee dues stay compact on cards (`₹1,200`).
String formatRupees(double amount, {bool alwaysShowPaise = false}) {
  final negative = amount < 0;
  // Work in paise to avoid 0.1 + 0.2 style artefacts when rounding.
  final paiseTotal = (amount.abs() * 100).round();
  final rupees = paiseTotal ~/ 100;
  final paise = paiseTotal % 100;

  final grouped = _indianGrouping(rupees.toString());
  final fraction = (paise != 0 || alwaysShowPaise)
      ? '.${paise.toString().padLeft(2, '0')}'
      : '';
  return '${negative ? '-' : ''}₹$grouped$fraction';
}

/// Compact form for tight spaces: `₹1.2L`, `₹45.3K`, `₹980`.
String formatRupeesCompact(double amount) {
  final abs = amount.abs();
  final sign = amount < 0 ? '-' : '';
  String trim(double v) => v >= 100
      ? v.toStringAsFixed(0)
      : v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  if (abs >= 1e7) return '$sign₹${trim(abs / 1e7)}Cr';
  if (abs >= 1e5) return '$sign₹${trim(abs / 1e5)}L';
  if (abs >= 1e3) return '$sign₹${trim(abs / 1e3)}K';
  return formatRupees(amount);
}

String _indianGrouping(String digits) {
  if (digits.length <= 3) return digits;
  final lastThree = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final groups = <String>[];
  while (rest.length > 2) {
    groups.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) groups.insert(0, rest);
  return '${groups.join(',')},$lastThree';
}

/// Variant weights are stored in grams (the original UI suffixed "g").
/// `250` → `250 g`, `1000` → `1 kg`, `1500` → `1.5 kg`.
String formatGrams(double grams) {
  if (grams >= 1000) {
    final kg = grams / 1000;
    return '${_trimDecimal(kg)} kg';
  }
  return '${_trimDecimal(grams)} g';
}

String _trimDecimal(double value) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  return value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}

/// Two-letter avatar initials.
String initialsOf(String first, [String last = '']) {
  String firstChar(String s) =>
      s.trim().isEmpty ? '' : s.trim()[0].toUpperCase();
  final result = '${firstChar(first)}${firstChar(last)}';
  return result.isEmpty ? '?' : result;
}
