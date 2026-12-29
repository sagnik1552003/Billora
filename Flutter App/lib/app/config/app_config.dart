import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runtime configuration injected at build time with
/// `flutter run --dart-define-from-file=env/env.json`.
///
/// All of it is optional. Without the Supabase values there are no accounts
/// and data stays on the phone; without the detection URL, scanning is off.
class AppConfig {
  const AppConfig({
    required this.detectionApiUrl,
    this.supabaseUrl = '',
    this.supabaseKey = '',
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
        detectionApiUrl: String.fromEnvironment('DETECTION_API_URL'),
        supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
        supabaseKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
      );

  /// Base URL of the YOLOv8 detection service, e.g. `http://192.168.1.20:5000`.
  /// Empty when not configured.
  final String detectionApiUrl;

  /// e.g. `https://abcdefgh.supabase.co`.
  final String supabaseUrl;

  /// The *publishable* key. It ships inside the app, so it's public by
  /// design: Row Level Security protects the data. Never the secret key.
  final String supabaseKey;

  /// Whether to use accounts and cloud storage (ADR-019).
  bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}

final appConfigProvider =
    Provider<AppConfig>((ref) => AppConfig.fromEnvironment());
