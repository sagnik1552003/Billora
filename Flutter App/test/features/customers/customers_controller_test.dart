import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:billora/core/errors/app_exception.dart';
import 'package:billora/features/customers/application/customers_controller.dart';
import 'package:billora/features/customers/data/customer_repository.dart';
import 'package:billora/features/customers/domain/customer.dart';

import '../../helpers/fakes.dart';

void main() {
  late FakeCustomerRepository repo;
  late ProviderContainer container;

  ProviderContainer makeContainer() {
    final c = ProviderContainer(
      overrides: [customerRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    repo = FakeCustomerRepository([asha, bharat, chetan]);
    container = makeContainer();
  });

  CustomersController controller() =>
      container.read(customersControllerProvider.notifier);
  List<Customer> current() =>
      container.read(customersControllerProvider).requireValue;

  test('starts loading, then exposes the fetched customers', () async {
    expect(container.read(customersControllerProvider),
        isA<AsyncLoading<List<Customer>>>());
    await container.read(customersControllerProvider.future);
    expect(current(), [asha, bharat, chetan]);
  });

  test('two readers share one fetch (cached, kept alive)', () async {
    await container.read(customersControllerProvider.future);
    container
      ..read(khataSummaryProvider)
      ..read(customersControllerProvider);
    expect(repo.fetchCount, 1);
  });

  group('recordPayment', () {
    test('lowers the due, persists it, and updates the derived summary',
        () async {
      await container.read(customersControllerProvider.future);
      await controller().recordPayment(asha, 200);

      expect(current().firstWhere((c) => c.id == '1').due, 1000);
      expect(repo.customers.firstWhere((c) => c.id == '1').due, 1000);
      expect(container.read(khataSummaryProvider).requireValue.totalOutstanding,
          1350.5);
    });

    test('rejects payments above the due before calling the backend', () async {
      await container.read(customersControllerProvider.future);
      await expectLater(controller().recordPayment(chetan, 400),
          throwsA(isA<ValidationException>()));
      expect(repo.customers.firstWhere((c) => c.id == '3').due, 350.5);
    });

    test('rejects non-positive amounts', () async {
      await container.read(customersControllerProvider.future);
      await expectLater(controller().recordPayment(asha, 0),
          throwsA(isA<ValidationException>()));
    });

    test('is optimistic and rolls back only that customer when the save fails',
        () async {
      await container.read(customersControllerProvider.future);
      repo.failNextSave = const NetworkException();

      final pending = controller().recordPayment(asha, 200);
      // Optimistic value is visible before the backend answers.
      expect(current().firstWhere((c) => c.id == '1').due, 1000);

      await expectLater(pending, throwsA(isA<NetworkException>()));
      expect(current().firstWhere((c) => c.id == '1').due, 1200);
      expect(current().firstWhere((c) => c.id == '3').due, 350.5);
    });
  });

  test('addToKhata increases the due', () async {
    await container.read(customersControllerProvider.future);
    final saved = await controller().addToKhata(bharat, 99.99);
    expect(saved.due, 99.99);
    expect(current().firstWhere((c) => c.id == '2').hasDue, isTrue);
  });

  group('addCustomer', () {
    test('refetches so the new row has its server id', () async {
      await container.read(customersControllerProvider.future);
      await controller().addCustomer(const Customer(
          firstName: 'Divya', surname: 'K', phone: '+919999999999', due: 0));
      final divya = current().firstWhere((c) => c.firstName == 'Divya');
      expect(divya.id, isNotNull);
    });

    test('rejects a duplicate name (rows were historically matched by name)',
        () async {
      await container.read(customersControllerProvider.future);
      await expectLater(
        controller().addCustomer(const Customer(
            firstName: 'asha', surname: 'PATEL', phone: '', due: 0)),
        throwsA(isA<ValidationException>()),
      );
    });
  });

  test('a failed refresh keeps the previous data and rethrows', () async {
    await container.read(customersControllerProvider.future);
    repo.failNextFetch = const NetworkException();

    await expectLater(controller().refresh(), throwsA(isA<NetworkException>()));
    final state = container.read(customersControllerProvider);
    expect(state.hasError, isTrue);
    expect(state.valueOrNull, [asha, bharat, chetan]);
  });
}
