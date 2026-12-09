import 'dart:ui' show Rect;

/// Result of a successful face detection + descriptor computation.
class FaceDescriptor {
  const FaceDescriptor({
    required this.descriptor,
    required this.score,
    required this.box,
  });

  /// 128 floats, the same format as face-api.js `detection.descriptor`.
  /// Send it as the `encoding` field to the FRISTA API.
  final List<double> descriptor;

  /// Detection confidence (0..1).
  final double score;

  /// Face bounding box in the coordinates of the original image.
  final Rect box;
}

/// Thrown when the engine cannot start or the image cannot be processed.
class FaceApiException implements Exception {
  FaceApiException(this.message);
  final String message;

  @override
  String toString() => 'FaceApiException: $message';
}
