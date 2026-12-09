import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:webview_flutter/webview_flutter.dart';

import 'asset_server.dart';
import 'face_descriptor.dart';

/// Runs face-api.js inside a hidden WebView and exposes it as a Dart API.
///
/// 1. Create one controller (e.g. in a State or a provider).
/// 2. Put a [FaceApiHost] in the widget tree with that controller.
/// 3. `await controller.ready`, then call [computeDescriptor].
class FaceApiController {
  FaceApiController() {
    webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('FaceApi', onMessageReceived: (m) => _onMessage(m.message));
  }

  /// The underlying controller, consumed by [FaceApiHost].
  late final WebViewController webViewController;

  final AssetServer _server = AssetServer();
  final Completer<void> _ready = Completer<void>();
  final Map<int, Completer<FaceDescriptor?>> _pending = {};
  Future<void>? _initFuture;
  int _nextId = 0;

  /// Completes when the models are loaded; completes with an error if loading fails.
  Future<void> get ready => _ready.future;

  /// Starts the local server and loads the page. Safe to call more than once.
  Future<void> initialize() => _initFuture ??= _init();

  Future<void> _init() async {
    try {
      await _server.start();
      await webViewController.loadRequest(Uri.parse('http://127.0.0.1:${_server.port}/'));
    } catch (e) {
      if (!_ready.isCompleted) _ready.completeError(FaceApiException('Gagal memulai engine: $e'));
    }
  }

  /// Detects the most confident face in [imageBytes] (JPEG/PNG) and returns its
  /// 128-float descriptor, or `null` when no face is found.
  ///
  /// [minConfidence] is the detector threshold. Images are downscaled so that
  /// the longest side is at most [maxSize] pixels before detection.
  Future<FaceDescriptor?> computeDescriptor(
    Uint8List imageBytes, {
    double minConfidence = 0.5,
    int maxSize = 640,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    await initialize();
    await ready;

    final id = _nextId++;
    final completer = Completer<FaceDescriptor?>();
    _pending[id] = completer;

    final url = _server.putImage(id, imageBytes);
    await webViewController.runJavaScript(
      'compute($id, ${jsonEncode(url)}, $minConfidence, $maxSize);',
    );

    return completer.future.timeout(timeout, onTimeout: () {
      _pending.remove(id);
      throw FaceApiException('Waktu habis saat memproses wajah');
    });
  }

  void _onMessage(String raw) {
    final msg = jsonDecode(raw) as Map<String, dynamic>;
    switch (msg['type']) {
      case 'ready':
        if (!_ready.isCompleted) _ready.complete();
      case 'initError':
        if (!_ready.isCompleted) {
          _ready.completeError(FaceApiException('Gagal memuat model: ${msg['message']}'));
        }
      case 'result':
        final completer = _pending.remove(msg['id'] as int);
        if (completer == null) return;
        if (msg['error'] != null) {
          completer.completeError(FaceApiException(msg['error'] as String));
        } else if (msg['found'] != true) {
          completer.complete(null);
        } else {
          final b = msg['box'] as Map<String, dynamic>;
          completer.complete(FaceDescriptor(
            descriptor: (msg['descriptor'] as List).map((e) => (e as num).toDouble()).toList(),
            score: (msg['score'] as num).toDouble(),
            box: Rect.fromLTWH(
              (b['x'] as num).toDouble(),
              (b['y'] as num).toDouble(),
              (b['width'] as num).toDouble(),
              (b['height'] as num).toDouble(),
            ),
          ));
        }
    }
  }

  /// Stops the local server and fails any pending requests.
  Future<void> dispose() async {
    for (final c in _pending.values) {
      c.completeError(FaceApiException('Controller di-dispose'));
    }
    _pending.clear();
    await _server.stop();
  }
}
