import 'package:camera/camera.dart' show XFile;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../customers/application/customers_controller.dart';
import '../../customers/domain/customer.dart';
import '../../inventory/application/inventory_controller.dart';
import '../../inventory/domain/inventory_item.dart';
import '../../object_detection/data/detection_repository.dart';
import '../../object_detection/domain/detection_result.dart';
import '../domain/bill.dart';
import '../domain/cart.dart';

// ─── Cart ───────────────────────────────────────────────────────────────────

/// The bill under construction. Synchronous state → a plain [Notifier];
/// all the arithmetic lives in the immutable [Cart].
class CartController extends Notifier<Cart> {
  @override
  Cart build() => Cart.empty;

  void loadDetections(DetectionResult result, List<InventoryItem> inventory) =>
      state = Cart.fromDetections(result.counts, inventory);

  void add(InventoryItem item) => state = state.add(item);
  void increment(int index) => state = state.increment(index);
  void decrement(int index) => state = state.decrement(index);
  void remove(int index) => state = state.remove(index);
  void selectOption(int index, int optionIndex) =>
      state = state.selectOption(index, optionIndex);
  void dismissUnmatched() => state = state.dismissUnmatched();
  void clear() => state = Cart.empty;
}

final cartControllerProvider =
    NotifierProvider<CartController, Cart>(CartController.new);

// ─── Scan ───────────────────────────────────────────────────────────────────

@immutable
class ScanState {
  const ScanState(
      {this.photos = const [], this.isDetecting = false, this.error});

  final List<XFile> photos;
  final bool isDetecting;
  final Object? error;

  ScanState copyWith(
          {List<XFile>? photos,
          bool? isDetecting,
          Object? error,
          bool clearError = false}) =>
      ScanState(
        photos: photos ?? this.photos,
        isDetecting: isDetecting ?? this.isDetecting,
        error: clearError ? null : (error ?? this.error),
      );
}

/// Photos captured in this scan session and the upload status.
///
/// Auto-disposed: leaving the scan screen discards half-finished captures.
/// The `CameraController` itself is *not* here — it's a platform resource
/// bound to the widget's lifecycle and app pause/resume, so it lives in the
/// scan screen's `State`.
class ScanController extends AutoDisposeNotifier<ScanState> {
  @override
  ScanState build() => const ScanState();

  void addPhoto(XFile photo) => state =
      state.copyWith(photos: [...state.photos, photo], clearError: true);

  void removePhoto(int index) => state = state.copyWith(
      photos: [...state.photos]..removeAt(index), clearError: true);

  /// Uploads the photos, matches detections against inventory and loads the
  /// cart. Returns true when the caller should navigate to checkout.
  Future<bool> detect() async {
    if (state.isDetecting) return false;
    state = state.copyWith(isDetecting: true, clearError: true);
    try {
      // Start loading inventory (usually already cached) while the upload
      // runs. `ignore()` only prevents an "unhandled error" report if the
      // upload fails first; awaiting below still surfaces the error.
      final inventoryFuture = ref.read(inventoryControllerProvider.future)
        ..ignore();
      final payloads = [
        for (final photo in state.photos)
          ImagePayload(fileName: photo.name, bytes: await photo.readAsBytes()),
      ];
      final result =
          await ref.read(detectionRepositoryProvider).detect(payloads);
      final inventory = await inventoryFuture;
      if (result.isEmpty) {
        throw const ValidationException(
            'No products were recognised. Try a closer, well-lit photo.');
      }
      ref
          .read(cartControllerProvider.notifier)
          .loadDetections(result, inventory);
      state = const ScanState();
      return true;
    } catch (e) {
      state = state.copyWith(isDetecting: false, error: e);
      return false;
    }
  }
}

final scanControllerProvider =
    AutoDisposeNotifierProvider<ScanController, ScanState>(ScanController.new);

// ─── Checkout ───────────────────────────────────────────────────────────────

/// Charges the current cart to a customer's khata and exposes the resulting
/// [Bill]. `AsyncValue` gives the picker its loading state, and the
/// in-flight guard prevents a double tap from charging twice.
class CheckoutController extends Notifier<AsyncValue<Bill?>> {
  @override
  AsyncValue<Bill?> build() => const AsyncData(null);

  Future<Bill?> chargeToKhata(Customer customer) async {
    if (state.isLoading) return null;
    final cart = ref.read(cartControllerProvider);
    if (cart.isEmpty) throw const ValidationException('The bill is empty.');

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final updated = await ref
          .read(customersControllerProvider.notifier)
          .addToKhata(customer, cart.subtotal);
      ref.read(cartControllerProvider.notifier).clear();
      return Bill(
        lines: cart.lines,
        total: cart.subtotal,
        customer: updated,
        previousDue: customer.due,
        createdAt: DateTime.now(),
      );
    });
    if (state case AsyncError(:final error)) throw error;
    return state.valueOrNull;
  }
}

final checkoutControllerProvider =
    NotifierProvider<CheckoutController, AsyncValue<Bill?>>(
        CheckoutController.new);
