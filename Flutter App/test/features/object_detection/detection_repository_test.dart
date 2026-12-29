import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:billora/core/errors/app_exception.dart';
import 'package:billora/features/object_detection/data/detection_repository.dart';
import 'package:billora/features/object_detection/domain/detection_result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Pins the wire contract with the (unchanged) detection server.
void main() {
  final images = [
    ImagePayload(
        fileName: 'shelf.jpg', bytes: Uint8List.fromList(List.filled(64, 7))),
    ImagePayload(
        fileName: 'shelf.jpg', bytes: Uint8List.fromList(List.filled(32, 9))),
  ];

  HttpDetectionRepository repoWith(MockClientHandler handler) =>
      HttpDetectionRepository(
          client: MockClient(handler), baseUrl: 'http://10.0.0.5:5000/');

  test('POSTs a multipart zip under the `images` field to /predict', () async {
    late http.Request captured;
    final repo = repoWith((request) async {
      captured = request;
      return http.Response(
          jsonEncode({
            'detections': {'Bingo': 2},
            'boxes': [
              [1, 2, 3, 4],
              [5, 6, 7, 8]
            ]
          }),
          200);
    });

    final result = await repo.detect(images);

    expect(captured.method, 'POST');
    expect(captured.url.toString(), 'http://10.0.0.5:5000/predict');
    expect(captured.headers['content-type'], startsWith('multipart/form-data'));
    final body = latin1.decode(captured.bodyBytes);
    expect(body, contains('name="images"'));
    expect(body, contains('filename="captured_images.zip"'));
    expect(result.counts, {'Bingo': 2});
    expect(result.boxCount, 2);
  });

  test('zip entries are stored (not deflated), uniquely named, and round-trip',
      () {
    final zip = buildImageZip(images);
    final archive = ZipDecoder().decodeBytes(zip);
    expect(archive.files.map((f) => f.name), ['0_shelf.jpg', '1_shelf.jpg']);
    expect(archive.files.every((f) => f.name.endsWith('.jpg')), isTrue,
        reason: 'server filters on extension');
    expect(archive.files.first.content, images.first.bytes);
    expect(archive.files.first.compressionType, ArchiveFile.STORE);
  });

  test('a server error surfaces the message from the server', () async {
    final repo = repoWith((_) async => http.Response(
        jsonEncode({'error': 'No image files found in request'}), 400));
    await expectLater(
      repo.detect(images),
      throwsA(
        isA<ServerException>()
            .having((e) => e.statusCode, 'statusCode', 400)
            .having((e) => e.message, 'message', contains('No image files')),
      ),
    );
  });

  test('connection failures become a NetworkException with guidance', () async {
    final repo =
        repoWith((_) async => throw http.ClientException('Connection refused'));
    await expectLater(
      repo.detect(images),
      throwsA(isA<NetworkException>()
          .having((e) => e.message, 'message', contains('detection server'))),
    );
  });

  test('a non-JSON or wrongly shaped body is a DataFormatException', () async {
    await expectLater(
      repoWith((_) async => http.Response('[1,2]', 200)).detect(images),
      throwsA(isA<DataFormatException>()),
    );
    await expectLater(
      repoWith((_) async => http.Response('{"detections": "x"}', 200))
          .detect(images),
      throwsA(isA<DataFormatException>()),
    );
  });

  test('refuses to upload nothing', () async {
    final repo = repoWith((_) async => fail('should not be called'));
    await expectLater(
        repo.detect(const []), throwsA(isA<ValidationException>()));
  });

  test('DetectionResult drops zero counts and totals objects', () {
    final r = DetectionResult.fromJson(const {
      'detections': {'A': 2, 'B': 0, 'C': 1},
      'boxes': [],
    });
    expect(r.counts, {'A': 2, 'C': 1});
    expect(r.totalObjects, 3);
  });
}
