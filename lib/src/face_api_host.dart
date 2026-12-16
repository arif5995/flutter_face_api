import 'package:flutter/widgets.dart';

import 'face_api_controller.dart';

/// No longer needed: the engine is native now. Remove it from your widget tree.
@Deprecated('FaceApiHost tidak diperlukan lagi; hapus dari widget tree.')
class FaceApiHost extends StatelessWidget {
  const FaceApiHost({super.key, required this.controller});

  final FaceApiController controller;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
