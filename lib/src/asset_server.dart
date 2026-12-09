import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

/// Tiny loopback HTTP server that serves the bundled face-api.js assets and
/// hands images to the WebView. A local origin is needed because WebViews
/// block `fetch()` of `file://` URLs (used by face-api.js to load model weights).
class AssetServer {
  static const _prefix = 'packages/face_api_flutter/assets/face_api/';

  HttpServer? _server;
  final Map<int, Uint8List> _images = {};

  int get port => _server!.port;

  Future<void> start() async {
    if (_server != null) return;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    server.listen(_handle);
  }

  /// Registers image bytes; returns the URL path the page can fetch once.
  String putImage(int id, Uint8List bytes) {
    _images[id] = bytes;
    return '/__img/$id';
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _images.clear();
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      final path = req.uri.path;

      if (path.startsWith('/__img/')) {
        final bytes = _images.remove(int.tryParse(path.substring(7)));
        if (bytes == null) {
          res.statusCode = HttpStatus.notFound;
        } else {
          res.headers.contentType = ContentType('application', 'octet-stream');
          res.add(bytes);
        }
        await res.close();
        return;
      }

      // Block path traversal, only serve files from the asset folder.
      final rel = path == '/' ? 'index.html' : path.substring(1);
      if (rel.contains('..')) {
        res.statusCode = HttpStatus.forbidden;
        await res.close();
        return;
      }

      final data = await rootBundle.load('$_prefix$rel');
      res.headers.contentType = _contentType(rel);
      res.add(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      await res.close();
    } catch (_) {
      res.statusCode = HttpStatus.notFound;
      await res.close();
    }
  }

  ContentType _contentType(String name) {
    if (name.endsWith('.html')) return ContentType.html;
    if (name.endsWith('.js')) return ContentType('application', 'javascript', charset: 'utf-8');
    if (name.endsWith('.json')) return ContentType.json;
    return ContentType('application', 'octet-stream');
  }
}
