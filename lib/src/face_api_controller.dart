import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter/services.dart' show MethodChannel;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'face_descriptor.dart';
import 'face_math.dart';
import 'face_pipeline.dart';

/// Computes face-api.js compatible descriptors natively (ML Kit + TFLite).
///
/// Android uses ML Kit, iOS uses Apple Vision for detection. Create one controller, call [computeDescriptor] as often
/// as needed, then [dispose] it.
class FaceApiController {
  static const _vision = MethodChannel('face_api_flutter/vision');
  FaceDetector? _detector;
  FacePipeline? _pipeline;
  Future<void>? _initFuture;
  bool _disposed = false;

  /// Completes when the models are loaded; completes with an error if loading fails.
  Future<void> get ready => initialize();

  /// Loads the models. Safe to call more than once.
  Future<void> initialize() => _initFuture ??= _init();

  Future<void> _init() async {
    if (!Platform.isAndroid && !Platform.isIOS) throw FaceApiException('Hanya Android dan iOS yang didukung');
    try {
      final pipeline = await FacePipeline.load();
      if (_disposed) {
        pipeline.close();
        return;
      }
      _pipeline = pipeline;
      if (Platform.isAndroid) _detector = FaceDetector(options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate));
    } catch (e) {
      throw FaceApiException('Gagal memuat model: $e');
    }
  }

  /// Detects the largest face in [imageBytes] (JPEG/PNG) and returns its
  /// 128-float descriptor, or `null` when no face is found.
  Future<FaceDescriptor?> computeDescriptor(Uint8List imageBytes) async {
    _checkDisposed();
    await initialize();
    _checkDisposed();

    Directory? temp;
    try {
      final image = await decodeImage(imageBytes);

      // ML Kit reads from a file so that EXIF orientation is applied.
      temp = await Directory.systemTemp.createTemp('face_api');
      final file = await File('${temp.path}/image').writeAsBytes(imageBytes);
      _checkDisposed();
      final List<Rect> boxes;
      if (Platform.isIOS) {
        final raw = await _vision.invokeListMethod<Map>('detectFaces', file.path) ?? const [];
        boxes = [
          for (final m in raw)
            Rect.fromLTWH(
              (m['x'] as num).toDouble() * image.width,
              (m['y'] as num).toDouble() * image.height,
              (m['width'] as num).toDouble() * image.width,
              (m['height'] as num).toDouble() * image.height,
            ),
        ];
      } else {
        boxes = (await _detector!.processImage(InputImage.fromFilePath(file.path))).map((f) => f.boundingBox).toList();
      }
      _checkDisposed();
      if (boxes.isEmpty) return null;

      final rect = boxes.reduce((a, b) => a.width * a.height >= b.width * b.height ? a : b);
      final face = Box.clipped(rect.left, rect.top, rect.width, rect.height, image);
      if (min(face.width, face.height) <= 0) return null;

      return FaceDescriptor(
        descriptor: _pipeline!.describe(image, face).toList(),
        box: Rect.fromLTWH(face.x.toDouble(), face.y.toDouble(), face.width.toDouble(), face.height.toDouble()),
      );
    } on FaceApiException {
      rethrow;
    } catch (e) {
      throw FaceApiException('Gagal memproses gambar: $e');
    } finally {
      // The temporary file holds a face photo, so always remove it.
      await temp?.delete(recursive: true);
    }
  }

  void _checkDisposed() {
    if (_disposed) throw FaceApiException('Controller di-dispose');
  }

  /// Releases the models and the detector.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _pipeline?.close();
    await _detector?.close();
  }
}
