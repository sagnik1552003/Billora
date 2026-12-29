/// Form validators. Each returns `null` when valid, otherwise a message,
/// matching Flutter's `FormFieldValidator<String>` signature.
library;

abstract final class Validators {
  static String? required(String? value, {String field = 'This field'}) {
    if (value == null || value.trim().isEmpty) return '$field is required';
    return null;
  }

  /// Catches typos only; the confirmation email is the real check.
  static String? email(String? value) {
    final valid =
        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((value ?? '').trim());
    return valid ? null : 'Enter a valid email address';
  }

  /// Supabase's default minimum length.
  static String? newPassword(String? value) => (value ?? '').length < 6
      ? 'Use at least 6 characters'
      : null;

  /// Indian mobile numbers: 10 digits, optional +91 / 0 prefix and spaces.
  static String? indianMobile(String? value) {
    final digits = normalizeIndianMobile(value ?? '');
    if (digits == null) return 'Enter a 10-digit mobile number';
    return null;
  }

  /// Positive money amount. [max] enforces business limits such as
  /// "a payment can't exceed the outstanding due".
  static String? amount(String? value, {bool allowZero = false, double? max}) {
    final parsed = parseAmount(value);
    if (parsed == null) return 'Enter an amount';
    if (parsed < 0 || (!allowZero && parsed == 0)) {
      return allowZero
          ? 'Amount can\'t be negative'
          : 'Amount must be more than zero';
    }
    if (max != null && parsed > max + 0.001) {
      return 'Can\'t be more than the outstanding due';
    }
    return null;
  }
}

/// Parses user-typed amounts like `1,200`, ` 99.5 `, `₹ 40`.
double? parseAmount(String? value) {
  if (value == null) return null;
  final cleaned = value.replaceAll(RegExp(r'[₹,\s]'), '');
  if (cleaned.isEmpty) return null;
  return double.tryParse(cleaned);
}

/// Returns `+91XXXXXXXXXX`, or null if the input isn't a valid Indian mobile.
/// Stored format matches what the original app wrote (`"+91$value"`).
String? normalizeIndianMobile(String input) {
  var digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 12 && digits.startsWith('91')) {
    digits = digits.substring(2);
  }
  if (digits.length == 11 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  if (digits.length != 10) return null;
  return '+91$digits';
}
