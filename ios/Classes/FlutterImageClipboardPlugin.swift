import Flutter
import UIKit
import ImageIO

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
        // Animated WebP: GIF encoding is CPU-heavy — run off the main thread.
        DispatchQueue.global(qos: .userInitiated).async {
          // Animated WebP → Animated GIF ("com.compuserve.gif").
          // Natively supported by iOS ImageIO; satisfies WhatsApp's transparency + animation checks.
          let gifData = Self.createTransparentAnimatedGIF(from: rawData)

          var items: [String: Any] = [
            "org.webmproject.webp": rawData,
            "image/webp": rawData,
            "image/webp.wasticker": rawData,
            "net.whatsapp.image": rawData,
          ]

          if let gif = gifData {
            items["com.compuserve.gif"] = gif
            items["public.image"] = gif
          } else if let image = UIImage(contentsOfFile: path),
                    let pngData = Self.transparentPNG(from: image) {
            // fallback
            items["public.png"] = pngData
          }

          // UIPasteboard must be accessed on the main thread.
          DispatchQueue.main.async {
            UIPasteboard.general.setItems([items])
            result(nil)
          }
        }
      } else {
        // Static: Dart already encoded a transparent PNG — set as UIImage.
        if let image = UIImage(contentsOfFile: path) {
          UIPasteboard.general.image = image
        }
        result(nil)
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: – Helpers


  /// Draws [image] at 480×480 centred on a 512×512 transparent canvas and returns PNG data.
  /// The 16-px transparent border gives ~12 % alpha pixels, which guarantees
  /// WhatsApp iOS sticker detection recognizes opaque source images as stickers.
  private static func transparentPNG(from image: UIImage) -> Data? {
    let size = CGSize(width: 512, height: 512)
    UIGraphicsBeginImageContextWithOptions(size, false, 1.0)
    image.draw(in: CGRect(x: 16, y: 16, width: 480, height: 480))
    let result = UIGraphicsGetImageFromCurrentImageContext()
    UIGraphicsEndImageContext()
    return result?.pngData()
  }

  /// Helper to extract single frame delay from WebP properties.
  private static func getFrameDelay(source: CGImageSource, index: Int) -> Double {
    if let sourceProps = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any],
       let webpProps = sourceProps[kCGImagePropertyWebPDictionary as String] as? [String: Any],
       let delayVal = webpProps[kCGImagePropertyWebPDelayTime as String]
         ?? webpProps[kCGImagePropertyWebPUnclampedDelayTime as String],
       let delayNum = delayVal as? NSNumber,
       delayNum.doubleValue > 0 {
      return delayNum.doubleValue
    }
    return 0.1
  }

  /// Encodes animated WebP frames as an animated GIF.
  /// Source is expected to already be 512×512 from the server.
  private static func createTransparentAnimatedGIF(from rawData: Data) -> Data? {
    guard let source = CGImageSourceCreateWithData(rawData as CFData, nil) else { return nil }
    let totalFrames = CGImageSourceGetCount(source)
    if totalFrames <= 1 { return nil }

    return createGIF(source: source, totalFrames: totalFrames)
  }

  private static func createGIF(source: CGImageSource, totalFrames: Int) -> Data? {
    let mutableData = NSMutableData()
    let uti = "com.compuserve.gif" as CFString

    guard let destination = CGImageDestinationCreateWithData(
      mutableData as CFMutableData,
      uti,
      totalFrames,
      nil
    ) else {
      return nil
    }

    // Set GIF loop count (0 = infinite loop) and disable global color map
    // to generate optimal per-frame local color palettes (reduces pixelation/color distortion).
    let gifProperties = [
      kCGImagePropertyGIFDictionary as String: [
        kCGImagePropertyGIFLoopCount as String: 0,
        kCGImagePropertyGIFHasGlobalColorMap as String: false
      ]
    ]
    CGImageDestinationSetProperties(destination, gifProperties as CFDictionary)

    for index in 0..<totalFrames {
      guard let frameImage = CGImageSourceCreateImageAtIndex(source, index, nil) else {
        return nil
      }

      let delay = getFrameDelay(source: source, index: index)
      let frameProps: [String: Any] = [
        kCGImagePropertyGIFDictionary as String: [
          kCGImagePropertyGIFDelayTime as String: delay,
          kCGImagePropertyGIFUnclampedDelayTime as String: delay
        ]
      ]

      // Source is already 512×512 — add the frame directly without any redraw.
      CGImageDestinationAddImage(destination, frameImage, frameProps as CFDictionary)
    }

    if CGImageDestinationFinalize(destination) {
      return mutableData as Data
    }
    return nil
  }
}
