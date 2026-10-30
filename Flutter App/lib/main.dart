import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app/app.dart';
import 'core/data/legacy_import.dart';
import 'core/data/local_store.dart';

/// Composition root. Run with:
///   flutter run --dart-define-from-file=env/env.json
/// (the env file only configures the detection server; it's optional).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Opening the boxes up front lets repositories read them synchronously.
  await Hive.initFlutter();
  await LocalStore.open();
  await _importSupabaseExport();

  runApp(const ProviderScope(child: BilloraApp()));
}

/// Before the first frame, so the dashboard never shows a half-imported khata.
/// A bad export must not stop the app from starting.
Future<void> _importSupabaseExport() async {
  try {
    await LegacyImport.runOnce(
      meta: Hive.box<String>(LocalStore.meta),
      customers: RecordBox(Hive.box<String>(LocalStore.customers)),
      inventory: RecordBox(Hive.box<String>(LocalStore.inventory)),
      loadAsset: (path) async {
        try {
          return await rootBundle.loadString(path);
        } on FlutterError {
          return null; // not bundled: nothing to import
        }
      },
    );
  } catch (e) {
    debugPrint('Supabase import failed: $e');
  }
}
