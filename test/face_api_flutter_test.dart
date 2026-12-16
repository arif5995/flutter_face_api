import 'dart:math';
import 'dart:typed_data';

import 'package:face_api_flutter/src/face_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final image = Rgba(Uint8List(960 * 1280 * 4), 960, 1280);

  /// Titik mata dan mulut yang menghasilkan potongan besar.
  List<Point<double>> points() => [
    for (var i = 0; i < 68; i++)
      if (i >= 36 && i < 42)
        const Point(300.0, 500.0)
      else if (i >= 42 && i < 48)
        const Point(620.0, 500.0)
      else
        const Point(460.0, 850.0),
  ];

  test('alignDlib meniru batas lebar face-api.js (lebar wajah + x)', () {
    const face = Box(153, 299, 614, 722);
    final crop = alignDlib(points(), face, image);
    expect(crop.width, face.width + crop.x);
    expect(crop.width, lessThan(crop.height));
  });

  test('Box.clipped memangkas di tepi gambar', () {
    final box = Box.clipped(-10.5, 1200, 100, 200, image);
    expect([box.x, box.y, box.width, box.height], [0, 1200, 89, 80]);
  });
}
