import 'dart:convert';

import 'package:face_api_example/frista_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final enc = List<double>.filled(128, 0.1);

  test('match2 mengirim id + encoding dengan Bearer token', () async {
    late http.Request captured;
    final client = FristaClient(
      client: MockClient((req) async {
        captured = req;
        return http.Response(
          jsonEncode({'status': true, 'message': 'Data ditemukan', 'data': {'nama': 'X'}}),
          200,
        );
      }),
    );

    final r = await client.match('tok', '3212345678901234', enc);

    expect(captured.method, 'POST');
    expect(captured.url.toString(), 'https://frista.bpjs-kesehatan.go.id/frista-api/face/match2');
    expect(captured.headers['Authorization'], 'Bearer tok');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['id'], '3212345678901234');
    expect((body['encoding'] as List).length, 128);
    expect(r.success, isTrue);
    expect(r.data?['nama'], 'X');
  });

  test('menolak ID dan encoding yang tidak valid', () {
    final client = FristaClient(client: MockClient((_) async => http.Response('{}', 200)));
    expect(() => client.match('t', '123', enc), throwsArgumentError);
    expect(() => client.match('t', '3212345678901234', [1.0]), throwsArgumentError);
  });

  test('status false dianggap tidak berhasil', () async {
    final client = FristaClient(
      client: MockClient((_) async => http.Response(
          jsonEncode({'status': false, 'message': 'Verifikasi wajah gagal', 'data': {'distance': 99.3}}), 200)),
    );
    final r = await client.match('t', '3212345678901234', enc);
    expect(r.success, isFalse);
    expect(r.data?['distance'], 99.3);
  });
}
