import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:tflite_flutter/tflite_flutter.dart';

import 'face_math.dart';

/// Decode native; orientasi EXIF sudah diterapkan oleh Flutter.
Future<Rgba> decodeImage(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      return Rgba(data.buffer.asUint8List(), image.width, image.height);
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

/// Model landmark 68 titik dan recognition (bobot face-api.js dalam format TFLite).
class FacePipeline {
  FacePipeline._(this._landmark, this._recognition);
  final Interpreter _landmark, _recognition;

  static const _assets = 'packages/face_api_flutter/assets/tflite';

  static Future<FacePipeline> load() async {
    Future<Interpreter> open(String name) async {
      final interpreter = await Interpreter.fromAsset('$_assets/$name', options: InterpreterOptions()..threads = 2);
      interpreter.allocateTensors();
      return interpreter;
    }

    final pipeline = FacePipeline._(await open('landmark68.tflite'), await open('recognition.tflite'));
    // Warm-up, supaya pemanggilan pertama tidak lambat.
    _run(pipeline._landmark, Float32List(112 * 112 * 3));
    _run(pipeline._recognition, Float32List(150 * 150 * 3));
    return pipeline;
  }

  static Float32List _run(Interpreter interpreter, Float32List input) {
    interpreter.getInputTensor(0).data = input.buffer.asUint8List();
    interpreter.invoke();
    return Uint8List.fromList(interpreter.getOutputTensor(0).data).buffer.asFloat32List();
  }

  /// Descriptor 128 angka untuk wajah di dalam kotak [face].
  Float32List describe(Rgba image, Box face) {
    final points = toImagePoints(_run(_landmark, squareInput(image, face, 112, 255)), face);
    return _run(_recognition, squareInput(image, alignDlib(points, face, image), 150, 256));
  }

  void close() {
    _landmark.close();
    _recognition.close();
  }
}
