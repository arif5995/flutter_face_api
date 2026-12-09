import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'face_api_controller.dart';

/// Invisible widget that hosts the WebView running face-api.js.
///
/// Keep it mounted for as long as you need [FaceApiController.computeDescriptor],
/// e.g. at the bottom of a `Stack` in your screen.
class FaceApiHost extends StatefulWidget {
  const FaceApiHost({super.key, required this.controller});

  final FaceApiController controller;

  @override
  State<FaceApiHost> createState() => _FaceApiHostState();
}

class _FaceApiHostState extends State<FaceApiHost> {
  @override
  void initState() {
    super.initState();
    widget.controller.initialize();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 1,
      height: 1,
      child: Opacity(
        opacity: 0,
        child: WebViewWidget(controller: widget.controller.webViewController),
      ),
    );
  }
}
