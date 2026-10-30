import 'package:flutter_test/flutter_test.dart';
import 'package:billora/core/utils/formatters.dart';
import 'package:billora/core/utils/validators.dart';

void main() {
  group('formatRupees', () {
    test('uses Indian digit grouping (lakhs, crores)', () {
      expect(formatRupees(0), '₹0');
      expect(formatRupees(999), '₹999');
      expect(formatRupees(1000), '₹1,000');
      expect(formatRupees(123456), '₹1,23,456');
      expect(formatRupees(12345678), '₹1,23,45,678');
    });

    test('shows paise only when non-zero unless forced', () {
      expect(formatRupees(1200), '₹1,200');
      expect(formatRupees(1200.5), '₹1,200.50');
      expect(formatRupees(1200, alwaysShowPaise: true), '₹1,200.00');
    });

    test('rounds to the nearest paisa without float artefacts', () {
      expect(formatRupees(0.1 + 0.2), '₹0.30');
      expect(formatRupees(10.006), '₹10.01');
    });

    test('formats negatives with a leading minus', () {
      expect(formatRupees(-1500), '-₹1,500');
    });

    test('compact form', () {
      expect(formatRupeesCompact(980), '₹980');
      expect(formatRupeesCompact(45300), '₹45.3K');
      expect(formatRupeesCompact(120000), '₹1.2L');
      expect(formatRupeesCompact(25000000), '₹2.5Cr');
    });
  });

  group('formatGrams', () {
    test('switches to kg at 1000 g and trims trailing zeros', () {
      expect(formatGrams(250), '250 g');
      expect(formatGrams(1000), '1 kg');
      expect(formatGrams(1500), '1.5 kg');
      expect(formatGrams(1250), '1.25 kg');
    });
  });

  group('initialsOf', () {
    test('handles missing parts', () {
      expect(initialsOf('asha', 'patel'), 'AP');
      expect(initialsOf('asha'), 'A');
      expect(initialsOf('  '), '?');
    });
  });

  group('parseAmount', () {
    test('accepts typed formats shopkeepers use', () {
      expect(parseAmount('1,200'), 1200);
      expect(parseAmount(' ₹ 99.5 '), 99.5);
      expect(parseAmount(''), isNull);
      expect(parseAmount('abc'), isNull);
    });
  });

  group('normalizeIndianMobile', () {
    test('normalises common formats to +91XXXXXXXXXX', () {
      expect(normalizeIndianMobile('98765 43210'), '+919876543210');
      expect(normalizeIndianMobile('+91 98765 43210'), '+919876543210');
      expect(normalizeIndianMobile('09876543210'), '+919876543210');
    });

    test('rejects wrong lengths', () {
      expect(normalizeIndianMobile('12345'), isNull);
      expect(normalizeIndianMobile('98765432101234'), isNull);
    });
  });

  group('Validators.amount', () {
    test('requires a positive number', () {
      expect(Validators.amount(''), isNotNull);
      expect(Validators.amount('0'), isNotNull);
      expect(Validators.amount('0', allowZero: true), isNull);
      expect(Validators.amount('12.50'), isNull);
    });

    test('enforces the maximum (payment ≤ due)', () {
      expect(Validators.amount('500', max: 400), isNotNull);
      expect(Validators.amount('400', max: 400), isNull);
    });
  });
}
