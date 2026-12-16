import Flutter
import ImageIO
import UIKit
import Vision

/// Detects faces with Apple Vision. Returns boxes normalised to the
/// EXIF-oriented image, origin top-left, so Dart can scale them to pixels.
public class FaceApiFlutterPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "face_api_flutter/vision", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(FaceApiFlutterPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "detectFaces", let path = call.arguments as? String else {
      result(FlutterMethodNotImplemented)
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let url = URL(fileURLWithPath: path)
        var orientation = CGImagePropertyOrientation.up
        if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
           let raw = props[kCGImagePropertyOrientation] as? UInt32,
           let o = CGImagePropertyOrientation(rawValue: raw) {
          orientation = o
        }
        let request = VNDetectFaceRectanglesRequest()
        #if targetEnvironment(simulator)
        request.usesCPUOnly = true
        #endif
        try VNImageRequestHandler(url: url, orientation: orientation, options: [:]).perform([request])
        let faces = (request.results ?? []).map { f -> [String: Double] in
          let b = f.boundingBox  // normalised, origin bottom-left
          return ["x": Double(b.minX), "y": Double(1 - b.maxY), "width": Double(b.width), "height": Double(b.height)]
        }
        DispatchQueue.main.async { result(faces) }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "vision_error", message: error.localizedDescription, details: nil))
        }
      }
    }
  }
}
