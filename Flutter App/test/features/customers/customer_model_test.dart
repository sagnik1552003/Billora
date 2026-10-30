import 'package:flutter_test/flutter_test.dart';
import 'package:billora/features/customers/data/due_reminder_service.dart';
import 'package:billora/features/customers/domain/customer.dart';
import 'package:billora/features/customers/domain/khata_summary.dart';

import '../../helpers/fakes.dart';

void main() {
  group('Customer.fromRow', () {
    test('parses the legacy customerpage row shape', () {
      final c = Customer.fromRow(const {
        'id': 7,
        'details': {
          'name': 'Asha',
          'surname': 'Patel',
          'number': '+919876543210',
          'due': 1200.0
        },
      });
      expect(c.id, '7');
      expect(c.fullName, 'Asha Patel');
      expect(c.due, 1200);
    });

    test(
        'accepts integer and string dues (the old `as double` cast crashed on ints)',
        () {
      expect(
          Customer.fromRow(const {
            'details': {'name': 'A', 'due': 500}
          }).due,
          500);
      expect(
          Customer.fromRow(const {
            'details': {'name': 'A', 'due': '42.5'}
          }).due,
          42.5);
      expect(
          Customer.fromRow(const {
            'details': {'name': 'A'}
          }).due,
          0);
    });

    test('works without a row id (legacy name-based identity)', () {
      final c = Customer.fromRow(const {
        'details': {'name': 'A', 'surname': 'B'}
      });
      expect(c.id, isNull);
      expect(
          c.isSameRecord(
              const Customer(firstName: 'A', surname: 'B', phone: '', due: 9)),
          isTrue);
    });

    test('rejects rows without a usable name', () {
      expect(
          () => Customer.fromRow(const {
                'details': {'name': '  '}
              }),
          throwsFormatException);
      expect(() => Customer.fromRow(const {'details': 'oops'}),
          throwsFormatException);
    });

    test('toDetails writes exactly the legacy JSONB keys', () {
      expect(asha.toDetails(), {
        'name': 'Asha',
        'surname': 'Patel',
        'number': '+919876543210',
        'due': 1200.0
      });
    });
  });

  test('parseCustomerRows skips malformed rows instead of failing the list',
      () {
    final result = parseCustomerRows([
      {
        'id': 1,
        'details': {'name': 'Good', 'due': 10}
      },
      {
        'id': 2,
        'details': {'surname': 'NoName'}
      },
      {'id': 3},
    ]);
    expect(result.customers.map((c) => c.firstName), ['Good']);
    expect(result.skipped, 2);
  });

  test('copyWith rounds dues to whole paise', () {
    expect(asha.copyWith(due: 0.1 + 0.2).due, 0.3);
  });

  group('KhataSummary', () {
    test('aggregates only customers who owe money', () {
      final s = KhataSummary.fromCustomers(const [asha, bharat, chetan]);
      expect(s.totalOutstanding, 1550.5);
      expect(s.customerCount, 3);
      expect(s.debtorCount, 2);
      expect(s.settledCount, 1);
      expect(s.topDebtors, [asha, chetan]);
      expect(s.averageDue, closeTo(775.25, 0.001));
    });

    test('topDebtorShare measures concentration of dues', () {
      final many = [
        for (var i = 0; i < 10; i++)
          Customer(
              id: '$i',
              firstName: 'C$i',
              surname: '',
              phone: '',
              due: i == 0 ? 910 : 10),
      ];
      final s = KhataSummary.fromCustomers(many, topN: 1);
      expect(s.topDebtorShare, closeTo(910 / 1000, 1e-9));
    });

    test('is all zeros for an empty khata', () {
      final s = KhataSummary.fromCustomers(const []);
      expect(s.totalOutstanding, 0);
      expect(s.averageDue, 0);
      expect(s.topDebtorShare, 0);
    });
  });

  test('SMS reminder URI encodes spaces as %20, not +', () {
    final uri = DueReminderService.buildUri(asha);
    expect(uri.scheme, 'sms');
    expect(uri.path, '+919876543210');
    expect(uri.query, contains('%20'));
    expect(uri.query, isNot(contains('+')));
    expect(Uri.decodeComponent(uri.query), contains('₹1,200 is due'));
  });
}
