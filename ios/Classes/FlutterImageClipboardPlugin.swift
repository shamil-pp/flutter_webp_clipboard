import Flutter
import UIKit

public class FlutterImageClipboardPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "clipboard_image", binaryMessenger: registrar.messenger())
    let instance = FlutterImageClipboardPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "copyImageToClipboard":
      guard let args = call.arguments as? [String: Any],
            let path = args["path"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing path", details: nil))
        return
      }

      let fileURL = URL(fileURLWithPath: path)
      guard let rawData = try? Data(contentsOf: fileURL) else {
        result(FlutterError(code: "UNAVAILABLE", message: "Cannot read file", details: nil))
        return
      }

      let isAnimated = args["isAnimated"] as? Bool ?? false
      if isAnimated {
        // Animated WebP: put raw bytes so WhatsApp can play it animated,
        // plus a transparent-border PNG so WhatsApp's sticker-detection check passes.
        var items: [String: Any] = ["org.webmproject.webp": rawData]
        if let image = UIImage(contentsOfFile: path),
           let pngData = Self.transparentPNG(from: image) {
          items["public.png"] = pngData
        }
        UIPasteboard.general.setItems([items])
      } else {
        // Static: Dart already encoded a transparent PNG — just set as UIImage.
        if let image = UIImage(contentsOfFile: path) {
          UIPasteboard.general.image = image
        }
      }
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: – Helpers

  /// Draws [image] at 480×480 centred on a 512×512 transparent canvas and
  /// returns PNG data.  The 16-px transparent border gives ~12 % alpha pixels,
  /// which is enough for WhatsApp iOS to recognise the result as a sticker.
  private static func transparentPNG(from image: UIImage) -> Data? {
    let size = CGSize(width: 512, height: 512)
    UIGraphicsBeginImageContextWithOptions(size, false, 1.0)
    image.draw(in: CGRect(x: 16, y: 16, width: 480, height: 480))
    let result = UIGraphicsGetImageFromCurrentImageContext()
    UIGraphicsEndImageContext()
    return result?.pngData()
  }
}
