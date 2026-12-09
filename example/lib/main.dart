import 'dart:io';

import 'package:face_api_flutter/face_api_flutter.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

void main() => runApp(const MaterialApp(home: DemoPage()));

class DemoPage extends StatefulWidget {
  const DemoPage({super.key});

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage> {
  final _face = FaceApiController();
  final _picker = ImagePicker();

  bool _modelsReady = false;
  bool _busy = false;
  String? _error;
  File? _image;
  FaceDescriptor? _result;
  Duration? _elapsed;

  @override
  void initState() {
    super.initState();
    _face.ready.then((_) {
      if (mounted) setState(() => _modelsReady = true);
    }).catchError((Object e) {
      if (mounted) setState(() => _error = e.toString());
    });
  }

  @override
  void dispose() {
    _face.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final picked = await _picker.pickImage(source: source, maxWidth: 1280, imageQuality: 90);
    if (picked == null) return;

    setState(() {
      _busy = true;
      _error = null;
      _result = null;
      _image = File(picked.path);
    });

    final sw = Stopwatch()..start();
    try {
      final r = await _face.computeDescriptor(await picked.readAsBytes());
      if (!mounted) return;
      setState(() {
        _result = r;
        _elapsed = sw.elapsed;
        if (r == null) _error = 'Wajah tidak terdeteksi. Coba foto lain.';
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('face_api_flutter demo')),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(_modelsReady ? 'Model siap.' : 'Memuat model...'),
              const SizedBox(height: 12),
              Row(children: [
                FilledButton.icon(
                  onPressed: _modelsReady && !_busy ? () => _pick(ImageSource.camera) : null,
                  icon: const Icon(Icons.photo_camera),
                  label: const Text('Kamera'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _modelsReady && !_busy ? () => _pick(ImageSource.gallery) : null,
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Galeri'),
                ),
              ]),
              if (_busy) const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
              if (_image != null) Padding(padding: const EdgeInsets.only(top: 12), child: Image.file(_image!, height: 260)),
              if (r != null) ...[
                const SizedBox(height: 12),
                Text('Skor deteksi: ${r.score.toStringAsFixed(3)}  |  ${_elapsed?.inMilliseconds} ms'),
                Text('Jumlah angka: ${r.descriptor.length}'),
                const SizedBox(height: 8),
                const Text('Encoding (kirim sebagai "encoding" ke FRISTA):'),
                SelectableText(
                  r.descriptor.map((e) => e.toStringAsFixed(6)).join(', '),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ],
            ],
          ),
          // Required: hidden WebView that runs face-api.js.
          Positioned(left: 0, bottom: 0, child: FaceApiHost(controller: _face)),
        ],
      ),
    );
  }
}
