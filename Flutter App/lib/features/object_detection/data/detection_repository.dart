import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../app/config/app_config.dart';
import '../../../core/errors/app_exception.dart';
import '../domain/detection_result.dart';

abstract interface class DetectionRepository {
  /// Runs YOLOv8 detection over [images] and returns per-class counts.
  Future<DetectionResult> detect(List<ImagePayload> images);

  /// Class names the model can recognise (`GET /classes`), sorted.
  Future<List<String>> fetchCatalog();
}

/// Client for the FastAPI inference service.
///
/// Wire contract (unchanged from the hackathon server): `multipart/form-data`
/// POST to `/predict` with one file field named `images` containing a zip of
/// `.jpg/.jpeg/.png/.webp` files. `GET /classes` returns `{"classes": [...]}`.
class HttpDetectionRepository implements DetectionRepository {
  HttpDetectionRepository({
    required http.Client client,
    required String baseUrl,
    this.timeout = const Duration(seconds: 90),
  })  : _client = client,
        _baseUrl = baseUrl.endsWith('/')
            ? baseUrl.substring(0, baseUrl.length - 1)
            : baseUrl;

  final http.Client _client;
  final String _baseUrl;

  /// Everything except scanning works without the server, so a missing URL
  /// is reported when scanning is attempted rather than blocking startup.
  Uri _endpoint(String path) {
    if (_baseUrl.isEmpty) {
      throw const NetworkException(
          message: 'Scanning needs the detection server. Set DETECTION_API_URL '
              'in env/env.json and restart the app.');
    }
    return Uri.parse('$_baseUrl/$path');
  }

  /// Generous: CPU inference on a laptop over several 720p photos is slow,
  /// and a premature timeout would make the cashier re-upload everything.
  final Duration timeout;

  @override
  Future<DetectionResult> detect(List<ImagePayload> images) async {
    if (images.isEmpty) {
      throw const ValidationException('Take at least one photo first.');
    }
    try {
      // Zip encoding is synchronous CPU work over several MB; run it off the
      // UI isolate so the "Identifying items…" animation keeps 60 fps.
      final endpoint = _endpoint('predict');
      final zip = await Isolate.run(() => buildImageZip(images));
      final request = http.MultipartRequest('POST', endpoint)
        ..files.add(http.MultipartFile.fromBytes('images', zip,
            filename: 'captured_images.zip'));

      final response = await _client.send(request).timeout(timeout);
      final body = await response.stream.bytesToString();

      if (response.statusCode != 200) {
        throw ServerException(_serverMessage(body),
            statusCode: response.statusCode);
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw const DataFormatException(
            'The detection server sent an unexpected response.');
      }
      return DetectionResult.fromJson(decoded.cast<String, Object?>());
    } on AppException {
      rethrow;
    } on http.ClientException catch (e) {
      throw NetworkException(
        message:
            "Can't reach the detection server. Make sure it's running and on the same Wi-Fi.",
        cause: e,
      );
    } on TimeoutException catch (e) {
      throw NetworkException(
        message:
            'The detection server took too long to respond. Try fewer photos.',
        cause: e,
      );
    } catch (e) {
      throw mapCommonError(e);
    }
  }

  @override
  Future<List<String>> fetchCatalog() async {
    try {
      final response =
          await _client.get(_endpoint('classes')).timeout(_catalogTimeout);
      if (response.statusCode != 200) {
        throw ServerException(_serverMessage(response.body),
            statusCode: response.statusCode);
      }
      final decoded = jsonDecode(response.body);
      final classes = decoded is Map ? decoded['classes'] : null;
      if (classes is! List) {
        throw const DataFormatException(
            'The detection server sent an unexpected response.');
      }
      final names = {
        for (final c in classes)
          if (c.toString().trim() case final name when name.isNotEmpty) name,
      }.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      return names;
    } on AppException {
      rethrow;
    } on http.ClientException catch (e) {
      throw NetworkException(cause: e);
    } catch (e) {
      throw mapCommonError(e);
    }
  }

  /// Short: the catalogue only powers suggestions, so give up quickly.
  static const _catalogTimeout = Duration(seconds: 10);

  static String _serverMessage(String body) {
    try {
      final json = jsonDecode(body);
      if (json is Map && json['error'] is String) {
        return 'Detection failed: ${json['error']}';
      }
    } catch (_) {/* fall through to generic message */}
    return 'The detection server returned an error.';
  }
}

/// Builds the zip expected by `/predict`. Entries are *stored*, not
/// deflated: JPEGs are already compressed, so deflate costs CPU for ~0%
/// size reduction. Top-level so it can run inside [Isolate.run].
Uint8List buildImageZip(List<ImagePayload> images) {
  final archive = Archive();
  for (final (i, image) in images.indexed) {
    final name =
        image.fileName.isEmpty ? 'capture_$i.jpg' : '${i}_${image.fileName}';
    archive.addFile(
        ArchiveFile(name, image.bytes.length, image.bytes)..compress = false);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final detectionRepositoryProvider = Provider<DetectionRepository>(
  (ref) => HttpDetectionRepository(
    client: ref.watch(httpClientProvider),
    baseUrl: ref.watch(appConfigProvider).detectionApiUrl,
  ),
);
