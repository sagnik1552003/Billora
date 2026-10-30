import 'dart:typed_data';

import 'package:camera/camera.dart' show XFile;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:billora/core/errors/app_exception.dart';
import 'package:billora/features/billing/application/billing_controllers.dart';
import 'package:billora/features/customers/application/customers_controller.dart';
import 'package:billora/features/customers/data/customer_repository.dart';
import 'package:billora/features/inventory/data/inventory_repository.dart';
import 'package:billora/features/object_detection/data/detection_repository.dart';
import 'package:billora/features/object_detection/domain/detection_result.dart';

import '../../helpers/fakes.dart';

class _FakeDetection implements DetectionRepository {
  _FakeDetection(this.result);
  DetectionResult result;
  AppException? error;
  List<ImagePayload>? lastPayload;

  @override
  Future<DetectionResult> detect(List<ImagePayload> images) async {
    lastPayload = images;
    if (error != null) throw error!;
    return result;
  }

  @override
  Future<List<String>> fetchCatalog() async => const [];
}

/// End-to-end through the application layer: photos → detection → cart →
/// charge to khata → bill. Only the repositories are faked.
void main() {
  late FakeCustomerRepository customers;
  late _FakeDetection detection;
  late ProviderContainer container;

  setUp(() {
    customers = FakeCustomerRepository([asha, bharat]);
    detection = _FakeDetection(
        const DetectionResult(counts: {'parle g': 2, 'Rasna': 1}, boxCount: 3));
    container = ProviderContainer(
      overrides: [
        customerRepositoryProvider.overrideWithValue(customers),
        inventoryRepositoryProvider
            .overrideWithValue(FakeInventoryRepository([parleG, rice])),
        detectionRepositoryProvider.overrideWithValue(detection),
      ],
    );
    addTearDown(container.dispose);
    // Keep the auto-disposed scan controller alive for the test's duration.
    container.listen(scanControllerProvider, (_, __) {});
  });

  // On IO platforms XFile.name derives from the path, as with real camera files.
  XFile photo(String name) =>
      XFile.fromData(Uint8List.fromList([1, 2, 3]), path: '/tmp/$name');

  test('scan → detect loads the cart and reports unmatched labels', () async {
    final scan = container.read(scanControllerProvider.notifier)
      ..addPhoto(photo('a.jpg'))
      ..addPhoto(photo('b.jpg'));

    expect(await scan.detect(), isTrue);

    // XFile.name splits on the host separator, so compare suffixes.
    expect(detection.lastPayload!.map((p) => p.fileName),
        [endsWith('a.jpg'), endsWith('b.jpg')]);
    final cart = container.read(cartControllerProvider);
    expect(cart.lines.single.item, parleG);
    expect(cart.lines.single.quantity, 2);
    expect(cart.unmatchedLabels, ['Rasna']);
    expect(container.read(scanControllerProvider).photos, isEmpty,
        reason: 'session reset after success');
  });

  test('detection failure keeps the photos and exposes the error for retry',
      () async {
    detection.error = const NetworkException();
    final scan = container.read(scanControllerProvider.notifier)
      ..addPhoto(photo('a.jpg'));

    expect(await scan.detect(), isFalse);

    final state = container.read(scanControllerProvider);
    expect(state.photos, hasLength(1));
    expect(state.error, isA<NetworkException>());
    expect(state.isDetecting, isFalse);
  });

  test('nothing recognised is an explained error, not an empty checkout',
      () async {
    detection.result = const DetectionResult(counts: {}, boxCount: 0);
    final scan = container.read(scanControllerProvider.notifier)
      ..addPhoto(photo('a.jpg'));
    expect(await scan.detect(), isFalse);
    expect(container.read(scanControllerProvider).error,
        isA<ValidationException>());
  });

  test(
      'charging adds the subtotal to the due, clears the cart and yields a bill',
      () async {
    await container.read(customersControllerProvider.future);
    container.read(cartControllerProvider.notifier)
      ..add(parleG)
      ..add(parleG)
      ..add(rice); // 2×10 + 65 = 85

    final bill = await container
        .read(checkoutControllerProvider.notifier)
        .chargeToKhata(asha);

    expect(bill!.total, 85);
    expect(bill.previousDue, 1200);
    expect(bill.customer.due, 1285);
    expect(customers.customers.firstWhere((c) => c.id == '1').due, 1285);
    expect(container.read(cartControllerProvider).isEmpty, isTrue);
    expect(container.read(khataSummaryProvider).requireValue.totalOutstanding,
        1285);
  });

  test('a failed charge keeps the cart so the cashier can retry', () async {
    await container.read(customersControllerProvider.future);
    container.read(cartControllerProvider.notifier).add(parleG);
    customers.failNextSave = const NetworkException();

    await expectLater(
      container.read(checkoutControllerProvider.notifier).chargeToKhata(asha),
      throwsA(isA<NetworkException>()),
    );
    expect(container.read(cartControllerProvider).lines, hasLength(1));
    expect(container.read(customersControllerProvider).requireValue.first.due,
        1200);
  });

  test('an empty cart cannot be charged', () async {
    await expectLater(
      container.read(checkoutControllerProvider.notifier).chargeToKhata(asha),
      throwsA(isA<ValidationException>()),
    );
  });
}
