import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'face_math.dart';
import 'frista_client.dart';
import 'pipeline.dart';

void main() => runApp(const MaterialApp(home: BenchPage()));

/// Membandingkan pipeline native dengan acuan face-api.js untuk foto di assets/samples/.
class BenchPage extends StatefulWidget {
  const BenchPage({super.key});

  @override
  State<BenchPage> createState() => _BenchPageState();
}

class _BenchPageState extends State<BenchPage> {
  String _log = '';
  bool _busy = false;

  // Encoding per foto: lama = face-api.js, baru = pipeline native + ML Kit.
  final Map<String, List<double>> _old = {};
  final Map<String, List<double>> _new = {};
  final _frista = FristaClient();
  final _tokenCtrl = TextEditingController();
  final _idCtrl = TextEditingController();
  String? _selected;
  String _matchLog = '';
  bool _matching = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bench());
  }

  @override
  void dispose() {
    _tokenCtrl.dispose();
    _idCtrl.dispose();
    super.dispose();
  }

  /// Mengirim encoding lama dan baru dari foto yang sama ke match2.
  /// Hasilnya hanya tampil di layar, tidak dicetak ke log.
  Future<void> _match() async {
    final name = _selected;
    if (name == null) return;
    final token = _tokenCtrl.text.trim();
    final id = _idCtrl.text.trim();
    setState(() {
      _matching = true;
      _matchLog = '';
    });
    try {
      if (token.isEmpty) throw ArgumentError('Isi token Bearer dulu');
      for (final (label, encoding) in [('LAMA (face-api.js)', _old[name]!), ('BARU (native)', _new[name]!)]) {
        final m = await _frista.match(token, id, encoding);
        if (!mounted) return;
        setState(() {
          _matchLog +=
              '$label\n  HTTP ${m.httpCode}, status ${m.body?['status']}, ${m.message}\n'
              '  score ${m.data?['score'] ?? '-'}, distance ${m.data?['distance'] ?? '-'}\n';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _matchLog += 'Gagal: $e\n');
    } finally {
      if (mounted) setState(() => _matching = false);
    }
  }

  void _add(String line) {
    debugPrint(line);
    if (mounted) setState(() => _log += '$line\n');
  }

  double _distance(List<double> a, List<dynamic> b) {
    var sum = 0.0;
    for (var i = 0; i < a.length; i++) {
      final d = a[i] - (b[i] as num);
      sum += d * d;
    }
    return sqrt(sum);
  }

  Future<void> _bench() async {
    setState(() {
      _busy = true;
      _log = '';
      _old.clear();
      _new.clear();
      _selected = null;
      _matchLog = '';
    });
    final detector = FaceDetector(options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate));
    FacePipeline? pipeline;
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final photos = manifest
          .listAssets()
          .where((a) => a.startsWith('assets/samples/') && !a.endsWith('.json'))
          .toList();
      if (photos.isEmpty) _add('Tidak ada foto. Jalankan poc/make_samples.py dulu.');
      pipeline = await FacePipeline.load();

      for (final asset in photos) {
        final bytes = (await rootBundle.load(asset)).buffer.asUint8List();
        final ref = jsonDecode(await rootBundle.loadString('$asset.json')) as Map<String, dynamic>;
        _add('--- ${asset.split('/').last}');

        final total = Stopwatch()..start();
        final image = await decodeImage(bytes);
        final decodeMs = total.elapsedMilliseconds;

        final ssd = (ref['box'] as List).cast<num>();
        final ssdBox = Box.clipped(ssd[0], ssd[1], ssd[2], ssd[3], image);
        try {
          // ML Kit membaca file (orientasi EXIF diterapkan).
          final file = File('${Directory.systemTemp.path}/bench.jpg')..writeAsBytesSync(bytes);
          final sw = Stopwatch()..start();
          final faces = await detector.processImage(InputImage.fromFilePath(file.path));
          final detectMs = sw.elapsedMilliseconds;
          file.deleteSync();

          if (faces.isEmpty) {
            _add('ML Kit: wajah tidak terdeteksi');
          } else {
            final r = faces
                .map((f) => f.boundingBox)
                .reduce((a, b) => a.width * a.height >= b.width * b.height ? a : b);
            final box = Box.clipped(r.left, r.top, r.width, r.height, image);
            final result = pipeline.describe(image, box);
            final totalMs = total.elapsedMilliseconds;
            final name = asset.split('/').last;
            _old[name] = [for (final v in ref['descriptor'] as List) (v as num).toDouble()];
            _new[name] = result.descriptor.toList();
            _add('kotak ML Kit: jarak ${_distance(result.descriptor, ref['descriptor']).toStringAsFixed(4)}');
            _add(
              'waktu: decode $decodeMs, deteksi $detectMs, landmark ${result.landmarkMs}, '
              'recognition ${result.recognitionMs}, total $totalMs ms',
            );
            String rel(num v, num size) => (v / size).toStringAsFixed(3);
            _add(
              'SSD relatif ke ML Kit: dx ${rel(ssd[0] - r.left, r.width)}, dy ${rel(ssd[1] - r.top, r.height)}, '
              'w ${rel(ssd[2], r.width)}, h ${rel(ssd[3], r.height)}',
            );
          }
        } catch (e) {
          _add('ML Kit gagal: $e');
        }

        // Kontrol: kotak SSD dari face-api.js, menguji kode Dart tanpa pengaruh detektor.
        final control = pipeline.describe(image, ssdBox);
        _add(
          'kotak SSD (kontrol): jarak ${_distance(control.descriptor, ref['descriptor']).toStringAsFixed(4)}',
        );
      }
      _add('SELESAI');
    } catch (e, s) {
      _add('Gagal: $e\n$s');
    } finally {
      pipeline?.close();
      await detector.close();
      if (mounted) {
        setState(() {
          _busy = false;
          _selected = _new.keys.firstOrNull;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pipeline native vs face-api.js')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton(onPressed: _busy ? null : _bench, child: Text(_busy ? 'Mengukur...' : 'Ulangi')),
          const SizedBox(height: 16),
          SelectableText(_log),
          if (_selected != null) ...[
            const Divider(height: 32),
            const Text('Uji match2: mengirim encoding wajah ke server BPJS.'),
            const SizedBox(height: 8),
            DropdownButton<String>(
              isExpanded: true,
              value: _selected,
              items: [for (final n in _new.keys) DropdownMenuItem(value: n, child: Text(n))],
              onChanged: _matching
                  ? null
                  : (v) => setState(() {
                      _selected = v;
                      _matchLog = '';
                      _idCtrl.clear();
                    }),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _tokenCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Token Bearer FRISTA',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _idCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'NIK / No. Kartu orang di foto ini',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _matching || _busy ? null : _match,
              child: Text(_matching ? 'Mengirim...' : 'Uji match2 (lama vs baru)'),
            ),
            const SizedBox(height: 8),
            SelectableText(_matchLog),
          ],
        ],
      ),
    );
  }
}
