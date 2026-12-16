import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:tflite_flutter/tflite_flutter.dart';

import 'face_math.dart';

/// Decode native; orientasi EXIF sudah diterapkan oleh Flutter.
Future<Rgba> decodeImage(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final image = (await codec.getNextFrame()).image;
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final result = Rgba(data.buffer.asUint8List(), image.width, image.height);
  image.dispose();
  codec.dispose();
  return result;
}

class FaceResult {
  FaceResult(this.descriptor, this.landmarks, this.landmarkMs, this.recognitionMs);
  final Float32List descriptor;
  final List<Point<double>> landmarks;
  final int landmarkMs, recognitionMs;
}

class FacePipeline {
  FacePipeline._(this._landmark, this._recognition);
  final Interpreter _landmark, _recognition;

  static Future<FacePipeline> load() async {
    Future<Interpreter> open(String name) async {
      final i = await Interpreter.fromAsset('assets/$name', options: InterpreterOptions()..threads = 2);
      i.allocateTensors();
      return i;
    }

    final p = FacePipeline._(await open('landmark68.tflite'), await open('recognition.tflite'));
    // Warm-up.
    _run(p._landmark, Float32List(112 * 112 * 3));
    _run(p._recognition, Float32List(150 * 150 * 3));
    return p;
  }

  static Float32List _run(Interpreter i, Float32List input) {
    i.getInputTensor(0).data = input.buffer.asUint8List();
    i.invoke();
    return Uint8List.fromList(i.getOutputTensor(0).data).buffer.asFloat32List();
  }

  FaceResult describe(Rgba image, Box face) {
    final sw = Stopwatch()..start();
    final points = toImagePoints(_run(_landmark, squareInput(image, face, 112, 255)), face);
    final landmarkMs = sw.elapsedMilliseconds;
    sw.reset();
    final descriptor = _run(_recognition, squareInput(image, alignDlib(points, face, image), 150, 256));
    return FaceResult(descriptor, points, landmarkMs, sw.elapsedMilliseconds);
  }

  void close() {
    _landmark.close();
    _recognition.close();
  }
}
