// Renders the real widget tree (real router, theme and widgets; fake
// repositories with sample data) to PNGs for visual review and the README.
// These are headless renders, not device captures: no platform blur
// differences, no camera.
//
// Skipped unless SCREENSHOT_OUT is set:
//   SCREENSHOT_OUT=../docs/screenshots flutter test test/screenshots
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:billora/app/app.dart';
import 'package:billora/app/config/app_config.dart';
import 'package:billora/app/router/app_router.dart';
import 'package:billora/app/router/routes.dart';
import 'package:billora/features/billing/application/billing_controllers.dart';
import 'package:billora/features/customers/data/customer_repository.dart';
import 'package:billora/features/customers/domain/customer.dart';
import 'package:billora/features/inventory/application/inventory_controller.dart';
import 'package:billora/features/inventory/data/inventory_repository.dart';
import 'package:billora/features/inventory/domain/inventory_item.dart';
import 'package:billora/features/object_detection/domain/detection_result.dart';

import '../helpers/fakes.dart';

final _out = Platform.environment['SCREENSHOT_OUT'];

/// Flutter SDK root: `FLUTTER_ROOT` if set, else derived from the
/// flutter_tester executable (`<root>/bin/cache/artifacts/engine/...`).
String get _fontDir {
  final root = Platform.environment['FLUTTER_ROOT'] ??
      Platform.resolvedExecutable
          .replaceAll(r'', '/')
          .split('/bin/cache/')
          .first;
  return '$root/bin/cache/artifacts/material_fonts';
}

Future<void> _loadFonts() async {
  Future<ByteData> f(String n) async =>
      ByteData.view(File('$_fontDir/$n').readAsBytesSync().buffer);
  final roboto = FontLoader('Roboto');
  for (final n in [
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
    'roboto-black.ttf',
    'roboto-light.ttf'
  ]) {
    roboto.addFont(f(n));
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(f('materialicons-regular.otf'));
  await icons.load();
}

final _customers = [
  asha,
  bharat,
  chetan,
  const Customer(
      id: '4',
      firstName: 'Deepa',
      surname: 'Iyer',
      phone: '+919811111111',
      due: 4320),
  const Customer(
      id: '5',
      firstName: 'Imran',
      surname: 'Khan',
      phone: '+919822222222',
      due: 785),
  const Customer(
      id: '6',
      firstName: 'Meera',
      surname: 'Joshi',
      phone: '+919833333333',
      due: 0),
  const Customer(
      id: '7',
      firstName: 'Rohit',
      surname: 'Verma',
      phone: '+919844444444',
      due: 2150),
  const Customer(
      id: '8',
      firstName: 'Sunita',
      surname: 'Das',
      phone: '+919855555555',
      due: 90),
];
final _items = [
  parleG,
  amulButter,
  rice,
  const InventoryItem(
      id: '14',
      name: 'Bingo Mad Angles',
      description: 'Masala, 66 g',
      pricing: FixedPrice(20)),
  const InventoryItem(
      id: '15',
      name: 'Tata Salt',
      description: 'Iodised, 1 kg',
      pricing: FixedPrice(28)),
  const InventoryItem(
    id: '16',
    name: 'Toor Dal',
    description: 'Loose',
    pricing: WeightPricing([
      WeightVariant(grams: 500, price: 85),
      WeightVariant(grams: 1000, price: 165)
    ]),
  ),
];

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 50));
  final boundary = tester
      .renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1.25));
  final bytes = await tester
      .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

Widget _frame(Widget app, Brightness b) => RepaintBoundary(
      key: const ValueKey('shot'),
      child: MediaQuery(
        data: MediaQueryData(
          size: const Size(400, 860),
          platformBrightness: b,
          disableAnimations: true,
          padding: const EdgeInsets.only(top: 24, bottom: 16),
          viewPadding: const EdgeInsets.only(top: 24, bottom: 16),
        ),
        child: app,
      ),
    );

void main() {
  if (_out == null) return;
  setUpAll(_loadFonts);

  for (final b in [Brightness.light, Brightness.dark]) {
    final tag = b == Brightness.light ? 'light' : 'dark';

    testWidgets('app screens $tag', (tester) async {
      tester.view.physicalSize = const Size(800, 1720);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.platformBrightnessTestValue = b;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(overrides: [
        appConfigProvider
            .overrideWithValue(const AppConfig(detectionApiUrl: 'http://x')),
        customerRepositoryProvider
            .overrideWithValue(FakeCustomerRepository(_customers)),
        inventoryRepositoryProvider
            .overrideWithValue(FakeInventoryRepository(_items)),
        productCatalogProvider
            .overrideWith((ref) async => ['Parle G', 'Basmati Rice']),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(_frame(
          UncontrolledProviderScope(
              container: container, child: const BilloraApp()),
          b));
      await tester.pump();
      await tester.pump();
      await _shot(tester, '01_dashboard_$tag');

      final router = container.read(routerProvider);
      router.go(Routes.khata);
      await tester.pumpAndSettle();
      await _shot(tester, '02_khata_$tag');

      router.go(Routes.inventory);
      await tester.pumpAndSettle();
      await _shot(tester, '03_inventory_$tag');

      unawaited(router.push(Routes.editItem('16')));
      await tester.pumpAndSettle();
      await _shot(tester, '04_item_editor_$tag');
      router.pop();
      await tester.pumpAndSettle();

      container.read(cartControllerProvider.notifier).loadDetections(
            const DetectionResult(
              counts: {
                'parle g': 3,
                'Toor_Dal': 1,
                'Butter_AmulLite': 2,
                'Maggi': 1
              },
              boxCount: 7,
            ),
            _items,
          );
      unawaited(router.push(Routes.checkout));
      await tester.pumpAndSettle();
      await _shot(tester, '05_checkout_$tag');

      unawaited(router.push(Routes.checkoutCustomer));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deepa Iyer'));
      await tester.pumpAndSettle();
      await _shot(tester, '06_confirm_charge_$tag');
      await tester.tap(find.text('Charge'));
      await tester.pumpAndSettle();
      await _shot(tester, '07_bill_$tag');

      router.go(Routes.khata);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rohit Verma'));
      await tester.pumpAndSettle();
      await _shot(tester, '08_customer_sheet_$tag');
    });
  }
}
