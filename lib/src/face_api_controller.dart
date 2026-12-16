import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'face_descriptor.dart';
import 'face_math.dart';
import 'face_pipeline.dart';

/// Computes face-api.js compatible descriptors natively (ML Kit + TFLite).
///
/// Android only for now. Create one controller, call [computeDescriptor] as often
/// as needed, then [dispose] it.
class FaceApiController {
  FaceDetector? _detector;
  FacePipeline? _pipeline;
  Future<void>? _initFuture;
  bool _disposed = false;

  /// Completes when the models are loaded; completes with an error if loading fails.
  Future<void> get ready => initialize();

  /// Loads the models. Safe to call more than once.
  Future<void> initialize() => _initFuture ??= _init();

  Future<void> _init() async {
    if (!Platform.isAndroid) throw FaceApiException('Saat ini hanya Android yang didukung');
    try {
      final pipeline = await FacePipeline.load();
      if (_disposed) {
        pipeline.close();
        return;
      }
      _pipeline = pipeline;
      _detector = FaceDetector(options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate));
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
      final faces = await _detector!.processImage(InputImage.fromFilePath(file.path));
      _checkDisposed();
      if (faces.isEmpty) return null;

      final rect = faces.map((f) => f.boundingBox).reduce((a, b) => a.width * a.height >= b.width * b.height ? a : b);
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
