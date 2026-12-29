import 'dart:async';
import 'dart:typed_data';

import 'package:billora/core/errors/app_exception.dart';
import 'package:billora/features/billing/application/billing_controllers.dart';
import 'package:billora/features/customers/application/customers_controller.dart';
import 'package:billora/features/customers/data/customer_repository.dart';
import 'package:billora/features/inventory/data/inventory_repository.dart';
import 'package:billora/features/object_detection/data/detection_repository.dart';
import 'package:billora/features/object_detection/domain/detection_result.dart';
import 'package:camera/camera.dart' show XFile;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

class _FakeDetection implements DetectionRepository {
  _FakeDetection(this.result);
  DetectionResult result;
  AppException? error;

  /// File names of each request, in the order they were sent.
  final requests = <List<String>>[];

  /// Lets a test hold requests "in flight" to observe the waiting state.
  Completer<void>? gate;

  @override
  Future<DetectionResult> detect(List<ImagePayload> images) async {
    requests.add([for (final image in images) image.fileName]);
    final (response, failure, wait) = (result, error, gate);
    if (wait != null) await wait.future;
    if (failure != null) throw failure;
    return response;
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

  test('each photo is sent as soon as it is taken, before Continue', () async {
    final scan = container.read(scanControllerProvider.notifier)
      ..addPhoto(photo('a.jpg'));
    expect(container.read(scanControllerProvider).identifyingCount, 1);
    await pumpEventQueue();

    // The first photo is already identified when the second one is taken.
    final first = container.read(scanControllerProvider).photos.single;
    expect(first.result?.totalObjects, 3);

    scan.addPhoto(photo('b.jpg'));
    await pumpEventQueue();

    // XFile.name splits on the host separator, so compare suffixes.
    expect(detection.requests, [
      [endsWith('a.jpg')],
      [endsWith('b.jpg')],
    ]);
  });

  test('scan → detect adds up the photos and reports unmatched labels',
      () async {
    final scan = container.read(scanControllerProvider.notifier)
      ..addPhoto(photo('a.jpg'))
      ..addPhoto(photo('b.jpg'));

    expect(await scan.detect(), isTrue);

    expect(detection.requests, hasLength(2), reason: 'nothing is sent twice');
    final cart = container.read(cartControllerProvider);
    expect(cart.lines.single.item, parleG);
    expect(cart.lines.single.quantity, 4);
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

  test('Continue waits for photos that are still being identified', () async {
    detection.gate = Completer<void>();
    final scan = container.read(scanControllerProvider.notifier)
      ..addPhoto(photo('a.jpg'));
    var finished = false;
    final done = scan.detect().then((ok) {
      finished = true;
      return ok;
    });

    await pumpEventQueue();
    expect(finished, isFalse);
    expect(container.read(scanControllerProvider).isDetecting, isTrue);

    detection.gate!.complete();
    expect(await done, isTrue);
  });

  test('retrying re-sends only the photo that failed', () async {
    final scan = container.read(scanControllerProvider.notifier);
    detection.error = const NetworkException();
    scan.addPhoto(photo('a.jpg'));
    await pumpEventQueue();
    expect(container.read(scanControllerProvider).visibleError,
        isA<NetworkException>());

    detection.error = null;
    scan.addPhoto(photo('b.jpg'));
    await pumpEventQueue();

    expect(await scan.detect(), isTrue);
    expect(detection.requests, [
      [endsWith('a.jpg')],
      [endsWith('b.jpg')],
      [endsWith('a.jpg')],
    ]);
  });

  test('a photo removed while being identified is not billed', () async {
    detection.gate = Completer<void>();
    final scan = container.read(scanControllerProvider.notifier)
      ..addPhoto(photo('a.jpg'))
      ..addPhoto(photo('b.jpg'));
    await pumpEventQueue();
    scan.removePhoto(container.read(scanControllerProvider).photos.first.id);
    detection.gate!.complete();

    expect(await scan.detect(), isTrue);
    expect(
        container.read(cartControllerProvider).lines.single.quantity, 2);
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
