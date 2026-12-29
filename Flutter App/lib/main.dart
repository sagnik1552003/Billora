import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/config/app_config.dart';
import 'app/session_scope.dart';
import 'core/data/legacy_import.dart';
import 'core/data/local_store.dart';
import 'features/auth/data/auth_repository.dart';

/// Composition root. Run with:
///   flutter run --dart-define-from-file=env/env.json
/// Without the Supabase values in that file, Billora runs with no accounts
/// and keeps its data on the phone.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final config = AppConfig.fromEnvironment();
  AuthRepository? auth;
  if (config.hasSupabase) {
    // Restores the last session, so the sign-in screen doesn't flash.
    await Supabase.initialize(
        url: config.supabaseUrl, anonKey: config.supabaseKey);
    auth = SupabaseAuthRepository(Supabase.instance.client.auth);
  } else {
    // Opening the boxes up front lets repositories read them synchronously.
    await Hive.initFlutter();
    await LocalStore.open();
    await _importSupabaseExport();
  }

  runApp(SessionScope(auth: auth, child: const BilloraApp()));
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
