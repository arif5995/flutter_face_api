import 'dart:convert';

import 'package:http/http.dart' as http;

/// Hasil pemanggilan `POST /frista-api/face/match2`.
class MatchResult {
  MatchResult({required this.httpCode, required this.body});

  final int httpCode;
  final Map<String, dynamic>? body;

  bool get success => httpCode == 200 && body?['status'] == true;
  String get message => (body?['message'] ?? '').toString();
  Map<String, dynamic>? get data => body?['data'] as Map<String, dynamic>?;
}

/// Klien minimal untuk endpoint FRISTA `face/match2`.
class FristaClient {
  FristaClient({this.baseUrl = 'https://frista.bpjs-kesehatan.go.id', http.Client? client})
      : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  /// Verifikasi [encoding] (128 angka) terhadap [id] (NIK 16 digit / no. kartu 13 digit).
  Future<MatchResult> match(String token, String id, List<double> encoding) async {
    if (!RegExp(r'^(\d{13}|\d{16})$').hasMatch(id)) {
      throw ArgumentError('ID harus 13 atau 16 digit angka');
    }
    if (encoding.length != 128) {
      throw ArgumentError('Encoding harus 128 angka');
    }

    final r = await _client
        .post(
          Uri.parse('$baseUrl/frista-api/face/match2'),
          headers: {
            'Accept': '*/*',
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'id': id, 'encoding': encoding}),
        )
        .timeout(const Duration(seconds: 30));

    Map<String, dynamic>? body;
    try {
      body = jsonDecode(r.body) as Map<String, dynamic>?;
    } catch (_) {}
    return MatchResult(httpCode: r.statusCode, body: body);
  }
}
