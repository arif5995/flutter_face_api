import 'dart:io';

import 'package:face_api_flutter/face_api_flutter.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'frista_client.dart';

void main() => runApp(const MaterialApp(home: DemoPage()));

class DemoPage extends StatefulWidget {
  const DemoPage({super.key});

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage> {
  final _face = FaceApiController();
  final _picker = ImagePicker();
  final _frista = FristaClient();
  final _tokenCtrl = TextEditingController();
  final _idCtrl = TextEditingController();

  bool _modelsReady = false;
  bool _busy = false;
  String? _error;
  File? _image;
  FaceDescriptor? _result;
  Duration? _elapsed;
  bool _matching = false;
  MatchResult? _match;
  String? _matchError;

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
    _tokenCtrl.dispose();
    _idCtrl.dispose();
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
      _match = null;
      _matchError = null;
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

  Future<void> _verify() async {
    final r = _result;
    if (r == null) return;
    final token = _tokenCtrl.text.trim();
    if (token.isEmpty) {
      setState(() => _matchError = 'Isi token Bearer dulu.');
      return;
    }

    setState(() {
      _matching = true;
      _match = null;
      _matchError = null;
    });
    try {
      final m = await _frista.match(token, _idCtrl.text.trim(), r.descriptor);
      if (mounted) setState(() => _match = m);
    } catch (e) {
      if (mounted) setState(() => _matchError = e.toString());
    } finally {
      if (mounted) setState(() => _matching = false);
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
              const SizedBox(height: 16),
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
                  labelText: 'NIK (16 digit) / No. Kartu BPJS (13 digit)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              const SizedBox(height: 4),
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
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _matching ? null : _verify,
                  icon: const Icon(Icons.verified_user),
                  label: const Text('Verifikasi ke FRISTA (match2)'),
                ),
                if (_matching) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
                if (_matchError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_matchError!, style: const TextStyle(color: Colors.red)),
                  ),
                if (_match != null) _MatchCard(result: _match!),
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

class _MatchCard extends StatelessWidget {
  const _MatchCard({required this.result});

  final MatchResult result;

  @override
  Widget build(BuildContext context) {
    final d = result.data;
    return Card(
      color: result.success ? Colors.green.shade50 : Colors.orange.shade50,
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result.success ? 'Cocok' : 'Tidak berhasil',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text('HTTP ${result.httpCode}  |  ${result.message}'),
            if (d != null) ...[
              const SizedBox(height: 6),
              for (final e in d.entries) Text('${e.key}: ${e.value}'),
            ],
          ],
        ),
      ),
    );
  }
}
