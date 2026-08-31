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
      Self.prepareSticker(
        rawData: rawData,
        isAnimated: isAnimated
      ) { preparedData in
        guard let preparedData else {
          result(
            FlutterError(
              code: "STICKER_PREPARATION_FAILED",
              message: "Could not prepare sticker for the clipboard",
              details: nil
            )
          )
          return
        }

        if isAnimated {
          UIPasteboard.general.setItems([[
            "org.webmproject.webp": rawData,
            "image/webp": rawData,
            "image/webp.wasticker": rawData,
            "net.whatsapp.image": rawData,
            "com.compuserve.gif": preparedData,
            "public.image": preparedData,
          ]])
        } else if let image = UIImage(data: preparedData) {
          UIPasteboard.general.image = image
        }
        result(nil)
      }

    case "prepareStickerForTransfer":
      guard
        let args = call.arguments as? [String: Any],
        let typedData = args["bytes"] as? FlutterStandardTypedData,
        let isAnimated = args["isAnimated"] as? Bool
      else {
        result(
          FlutterError(
            code: "INVALID_ARGS",
            message: "Missing sticker bytes or animation status",
            details: nil
          )
        )
        return
      }

      Self.prepareSticker(
        rawData: typedData.data,
        isAnimated: isAnimated
      ) { preparedData in
        guard let preparedData else {
          result(
            FlutterError(
              code: "STICKER_PREPARATION_FAILED",
              message: "Could not prepare sticker for transfer",
              details: nil
            )
          )
          return
        }
        result(FlutterStandardTypedData(bytes: preparedData))
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: – Helpers

  /// Sticker encoding is performed away from the platform thread. Completion
  /// returns on the main thread because Flutter results and UIPasteboard must
  /// be used there.
  private static func prepareSticker(
    rawData: Data,
    isAnimated: Bool,
    completion: @escaping (Data?) -> Void
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      let preparedData = isAnimated
        ? animatedGIF(from: rawData)
        : transparentPNG(from: rawData)
      DispatchQueue.main.async {
        completion(preparedData)
      }
    }
  }

  /// Draws the image at 480×480 centred on a transparent 512×512 canvas.
  /// The border guarantees enough transparent pixels for WhatsApp to classify
  /// even a fully opaque source as a sticker.
  private static func transparentPNG(from rawData: Data) -> Data? {
    guard let image = UIImage(data: rawData) else { return nil }
    let size = CGSize(width: 512, height: 512)
    UIGraphicsBeginImageContextWithOptions(size, false, 1.0)
    image.draw(in: CGRect(x: 16, y: 16, width: 480, height: 480))
    let result = UIGraphicsGetImageFromCurrentImageContext()
    UIGraphicsEndImageContext()
    return result?.pngData()
  }

  private static func frameDelay(source: CGImageSource, index: Int) -> Double {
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

  /// Encodes animated WebP frames as an animated GIF while preserving timing.
  private static func animatedGIF(from rawData: Data) -> Data? {
    guard let source = CGImageSourceCreateWithData(rawData as CFData, nil) else { return nil }
    let totalFrames = CGImageSourceGetCount(source)
    if totalFrames <= 1 { return nil }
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

      let delay = frameDelay(source: source, index: index)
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
