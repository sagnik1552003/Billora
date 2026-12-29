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

/// One captured photo and what the detection server said about it.
@immutable
class ScanPhoto {
  const ScanPhoto(
      {required this.id, required this.file, this.result, this.error});

  /// Identifies the photo while its upload is running, when its position in
  /// the list can still change.
  final int id;
  final XFile file;
  final DetectionResult? result;
  final Object? error;

  bool get isIdentifying => result == null && error == null;
}

@immutable
class ScanState {
  const ScanState(
      {this.photos = const [], this.isDetecting = false, this.error});

  final List<ScanPhoto> photos;

  /// The cashier tapped Continue and is waiting for the last results.
  final bool isDetecting;
  final Object? error;

  int get identifyingCount => photos.where((p) => p.isIdentifying).length;

  /// The error to show: from Continue, or else from the first failed photo.
  Object? get visibleError =>
      error ?? photos.map((p) => p.error).nonNulls.firstOrNull;

  ScanState copyWith(
          {List<ScanPhoto>? photos,
          bool? isDetecting,
          Object? error,
          bool clearError = false}) =>
      ScanState(
        photos: photos ?? this.photos,
        isDetecting: isDetecting ?? this.isDetecting,
        error: clearError ? null : (error ?? this.error),
      );
}

/// Photos captured in this scan session and their detection results.
///
/// Each photo is sent as soon as it's taken, so the first ones are usually
/// identified while the cashier is still photographing the rest.
///
/// Auto-disposed: leaving the scan screen discards half-finished captures.
/// The `CameraController` itself is *not* here — it's a platform resource
/// bound to the widget's lifecycle and app pause/resume, so it lives in the
/// scan screen's `State`.
class ScanController extends AutoDisposeNotifier<ScanState> {
  /// Photo id → its latest detection request. These never complete with an
  /// error; failures are stored on the [ScanPhoto].
  final _requests = <int, Future<void>>{};
  int _nextId = 0;
  bool _disposed = false;

  @override
  ScanState build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    return const ScanState();
  }

  void addPhoto(XFile file) {
    final photo = ScanPhoto(id: _nextId++, file: file);
    state = state.copyWith(photos: [...state.photos, photo], clearError: true);
    _requests[photo.id] = _identify(photo);
  }

  /// A result that arrives after its photo was removed is ignored.
  void removePhoto(int id) => state = state.copyWith(photos: [
        for (final p in state.photos)
          if (p.id != id) p
      ], clearError: true);

  Future<void> _identify(ScanPhoto photo) async {
    final repository = ref.read(detectionRepositoryProvider);
    try {
      final payload = ImagePayload(
          fileName: photo.file.name, bytes: await photo.file.readAsBytes());
      final result = await repository.detect([payload]);
      _replace(ScanPhoto(id: photo.id, file: photo.file, result: result));
    } catch (e) {
      _replace(ScanPhoto(id: photo.id, file: photo.file, error: e));
    }
  }

  void _replace(ScanPhoto updated) {
    if (_disposed) return; // the cashier closed the scanner
    state = state.copyWith(photos: [
      for (final p in state.photos) p.id == updated.id ? updated : p,
    ]);
  }

  /// Waits for the photos still being identified (re-sending any that
  /// failed), then loads all the results into the cart. Returns true when
  /// the caller should navigate to checkout.
  Future<bool> detect() async {
    if (state.isDetecting) return false;
    state = state.copyWith(isDetecting: true, clearError: true);
    try {
      if (state.photos.isEmpty) {
        throw const ValidationException('Take at least one photo first.');
      }
      // Usually already cached. `ignore()` only prevents an "unhandled
      // error" report if a photo fails first; awaiting below still
      // surfaces the error.
      final inventoryFuture = ref.read(inventoryControllerProvider.future)
        ..ignore();

      for (final photo in state.photos) {
        if (photo.error == null) continue;
        final retry = ScanPhoto(id: photo.id, file: photo.file);
        _replace(retry);
        _requests[photo.id] = _identify(retry);
      }
      // A loop, because a photo captured just before Continue was tapped
      // can still be added while waiting.
      while (!_disposed && state.identifyingCount > 0) {
        await Future.wait([for (final p in state.photos) _requests[p.id]!]);
      }
      if (_disposed) return false;

      final photos = state.photos;
      for (final photo in photos) {
        if (photo.error case final error?) throw error;
      }
      final result = DetectionResult.merge([for (final p in photos) p.result!]);
      if (result.isEmpty) {
        throw const ValidationException(
            'No products were recognised. Try a closer, well-lit photo.');
      }
      final inventory = await inventoryFuture;
      if (_disposed) return false;
      ref
          .read(cartControllerProvider.notifier)
          .loadDetections(result, inventory);
      _requests.clear();
      state = const ScanState();
      return true;
    } catch (e) {
      if (!_disposed) state = state.copyWith(isDetecting: false, error: e);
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
