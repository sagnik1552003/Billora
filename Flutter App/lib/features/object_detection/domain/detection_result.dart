import 'package:flutter/foundation.dart';

import '../../../core/utils/json_reader.dart';

/// One photo to send for detection.
@immutable
class ImagePayload {
  const ImagePayload({required this.fileName, required this.bytes});

  final String fileName;
  final Uint8List bytes;
}

/// Parsed response of the Flask `POST /predict` endpoint:
/// `{"detections": {"<class name>": <count>, ...}, "boxes": [[x1,y1,x2,y2], ...]}`.
///
/// Counts are summed across all photos by the server, so photographing the
/// same shelf twice double-counts — the checkout screen lets the cashier
/// correct quantities before charging.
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

  /// YOLO class name → number of instances detected.
  final Map<String, int> counts;

  /// Bounding boxes returned (not drawn yet; see decisions.md §10).
  final int boxCount;

  bool get isEmpty => counts.isEmpty;
  int get totalObjects => counts.values.fold(0, (a, b) => a + b);
}
