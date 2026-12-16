// Tiruan pemotongan dan alignment face-api.js v0.22.2 (Dart murni).
// Jangan "dirapikan": setiap perbedaan menggeser hasil encoding.

import 'dart:math';
import 'dart:typed_data';

class Rgba {
  Rgba(this.bytes, this.width, this.height);
  final Uint8List bytes;
  final int width, height;
}

class Box {
  const Box(this.x, this.y, this.width, this.height);
  final int x, y, width, height;

  /// floor lalu pangkas di tepi gambar, seperti extractFaces.
  static Box clipped(num x, num y, num width, num height, Rgba image) {
    final fx = x.floor(), fy = y.floor();
    final left = max(fx, 0), top = max(fy, 0);
    return Box(left, top, min(fx + width.floor(), image.width) - left, min(fy + height.floor(), image.height) - top);
  }

  @override
  String toString() => '[$x, $y, $width, $height]';
}

/// Potong [box], kecilkan ke persegi [size] (bilinear, padding hitam di tengah)
/// seperti imageToSquare, lalu normalisasi: (rgb - mean) / divisor.
Float32List squareInput(Rgba image, Box box, int size, double divisor) {
  const mean = [122.782, 117.001, 104.298];
  final scale = size / max(box.width, box.height);
  final dw = box.width * scale, dh = box.height * scale;
  final offX = dw < dh ? (dh - dw) / 2 : 0.0;
  final offY = dh < dw ? (dw - dh) / 2 : 0.0;
  final out = Float32List(size * size * 3);
  var k = 0;
  for (var j = 0; j < size; j++) {
    final cy = j + 0.5 - offY;
    final v = (cy / scale - 0.5).clamp(0.0, box.height - 1.0);
    final y0 = v.floor(), y1 = min(y0 + 1, box.height - 1);
    final fy = v - y0;
    for (var i = 0; i < size; i++) {
      final cx = i + 0.5 - offX;
      final inside = cx >= 0 && cx <= dw && cy >= 0 && cy <= dh;
      final u = (cx / scale - 0.5).clamp(0.0, box.width - 1.0);
      final x0 = u.floor(), x1 = min(x0 + 1, box.width - 1);
      final fx = u - x0;
      int at(int x, int y) => ((box.y + y) * image.width + box.x + x) * 4;
      final a = at(x0, y0), b = at(x1, y0), c = at(x0, y1), d = at(x1, y1);
      for (var ch = 0; ch < 3; ch++, k++) {
        var value = 0.0;
        if (inside) {
          final top = image.bytes[a + ch] * (1 - fx) + image.bytes[b + ch] * fx;
          final bottom = image.bytes[c + ch] * (1 - fx) + image.bytes[d + ch] * fx;
          value = (top * (1 - fy) + bottom * fy).roundToDouble();
        }
        out[k] = (value - mean[ch]) / divisor;
      }
    }
  }
  return out;
}

/// Keluaran model landmark (0..1 pada persegi 112) ke koordinat gambar asli.
List<Point<double>> toImagePoints(Float32List output, Box box) {
  final scale = 112 / max(box.width, box.height);
  final padX = box.width < box.height ? (box.height - box.width) * scale / 2 : 0.0;
  final padY = box.height < box.width ? (box.width - box.height) * scale / 2 : 0.0;
  return [
    for (var i = 0; i < 68; i++)
      Point(box.x + (output[2 * i] * 112 - padX) / scale, box.y + (output[2 * i + 1] * 112 - padY) / scale),
  ];
}

Point<double> _center(List<Point<double>> points) => points.reduce((a, b) => a + b) * (1 / points.length);

/// alignDlib: kotak wajah dari pusat kedua mata dan mulut. [face] adalah kotak dari detektor.
///
/// face-api.js membatasi lebar dan tinggi ke ukuran [face] ditambah posisi potongan. Batas yang
/// ganjil ini sengaja ditiru, supaya encoding-nya sama.
Box alignDlib(List<Point<double>> p, Box face, Rgba image) {
  final left = _center(p.sublist(36, 42));
  final right = _center(p.sublist(42, 48));
  final mouth = _center(p.sublist(48, 68));
  final size = ((left.distanceTo(mouth) + right.distanceTo(mouth)) / 2 / 0.45).floor();
  final ref = _center([left, right, mouth]);
  final x = max(0.0, ref.x - 0.5 * size).floor();
  final y = max(0.0, ref.y - 0.43 * size).floor();
  return Box.clipped(x, y, min(size, face.width + x), min(size, face.height + y), image);
}
