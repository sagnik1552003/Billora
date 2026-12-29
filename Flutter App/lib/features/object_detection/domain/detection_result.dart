import 'package:flutter/foundation.dart';

import '../../../core/utils/json_reader.dart';

/// One photo to send for detection.
@immutable
class ImagePayload {
  const ImagePayload({required this.fileName, required this.bytes});

  final String fileName;
  final Uint8List bytes;
}

/// Parsed response of the `POST /predict` endpoint:
/// `{"detections": {"<class name>": <count>, ...}, "boxes": [[x1,y1,x2,y2], ...]}`.
///
/// The scanner sends one photo per request and adds the results up with
/// [DetectionResult.merge], so photographing the same shelf twice
/// double-counts — the checkout screen lets the cashier correct quantities
/// before charging.
@immutable
class DetectionResult {
  const DetectionResult({required this.counts, required this.boxCount});

  factory DetectionResult.fromJson(Json json) {
    final raw = json.readMap('detections');
    final counts = <String, int>{
      for (final key in raw.keys) key: raw.readInt(key),
    }..removeWhere((_, count) => count <= 0);
    final boxes = json['boxes'];
    return DetectionResult(
        counts: counts, boxCount: boxes is List ? boxes.length : 0);
  }

  /// Adds up the counts from several photos, in photo order.
  factory DetectionResult.merge(Iterable<DetectionResult> results) {
    final counts = <String, int>{};
    var boxCount = 0;
    for (final result in results) {
      for (final MapEntry(key: name, value: count) in result.counts.entries) {
        counts[name] = (counts[name] ?? 0) + count;
      }
      boxCount += result.boxCount;
    }
    return DetectionResult(counts: counts, boxCount: boxCount);
  }

  /// YOLO class name → number of instances detected.
  final Map<String, int> counts;

  /// Bounding boxes returned (not drawn yet; see decisions.md §10).
  final int boxCount;

  bool get isEmpty => counts.isEmpty;
  int get totalObjects => counts.values.fold(0, (a, b) => a + b);
}
