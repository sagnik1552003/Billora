import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runtime configuration injected at build time with
/// `flutter run --dart-define-from-file=env/env.json`.
///
/// Optional: customers and inventory are stored on the phone, so the app runs
/// without any of it. Only scanning needs the detection server.
class AppConfig {
  const AppConfig({required this.detectionApiUrl});

  factory AppConfig.fromEnvironment() => const AppConfig(
        detectionApiUrl: String.fromEnvironment('DETECTION_API_URL'),
      );

  /// Base URL of the YOLOv8 detection service, e.g. `http://192.168.1.20:5000`.
  /// Empty when not configured.
  final String detectionApiUrl;
}

final appConfigProvider =
    Provider<AppConfig>((ref) => AppConfig.fromEnvironment());
