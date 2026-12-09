import 'package:flutter_test/flutter_test.dart';
import 'package:face_api_flutter/face_api_flutter.dart';

void main() {
  test('FaceApiException has readable message', () {
    expect(FaceApiException('x').toString(), contains('x'));
  });
}
