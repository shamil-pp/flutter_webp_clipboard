import Foundation
import ImageIO
import libwebp

/// Turns an animated sticker (WebP, or anything ImageIO reads) into an
/// animated GIF, keeping each frame's timing.
enum StickerGIFEncoder {
  static func animatedGIF(from rawData: Data) -> Data? {
    if isWebP(rawData) {
      return webpAnimatedGIF(from: rawData)
    }
    return imageIOAnimatedGIF(from: rawData)
  }

  private static func isWebP(_ data: Data) -> Bool {
    guard data.count >= 12 else { return false }
    return data.prefix(4).elementsEqual("RIFF".utf8)
      && data.subdata(in: 8..<12).elementsEqual("WEBP".utf8)
  }

  /// Animated WebPs are decoded with libwebp's animation decoder, which keeps
  /// the canvas between frames. ImageIO rebuilds every frame from the first
  /// one, so reading all frames cost O(n²): copying a 100-frame sticker took
  /// ~9 s on an iPhone 15.
  private static func webpAnimatedGIF(from rawData: Data) -> Data? {
    rawData.withUnsafeBytes { raw -> Data? in
      guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return nil }
      var input = WebPData(bytes: base, size: raw.count)
      var options = WebPAnimDecoderOptions()
      guard WebPAnimDecoderOptionsInit(&options) != 0 else { return nil }
      options.color_mode = MODE_rgbA
      options.use_threads = 0
      guard let decoder = WebPAnimDecoderNew(&input, &options) else { return nil }
      defer { WebPAnimDecoderDelete(decoder) }

      var info = WebPAnimInfo()
      guard WebPAnimDecoderGetInfo(decoder, &info) != 0, info.frame_count > 1 else { return nil }
      let width = Int(info.canvas_width)
      let height = Int(info.canvas_height)

      let output = NSMutableData()
      guard let destination = makeDestination(output, frameCount: Int(info.frame_count)) else {
        return nil
      }
      var previousTimestamp: Int32 = 0
      while WebPAnimDecoderHasMoreFrames(decoder) != 0 {
        var pixels: UnsafeMutablePointer<UInt8>?
        var timestamp: Int32 = 0
        guard WebPAnimDecoderGetNext(decoder, &pixels, &timestamp) != 0,
              let pixels,
              let frame = makeImage(pixels, width: width, height: height) else {
          return nil
        }
        let delay = Double(timestamp - previousTimestamp) / 1000
        previousTimestamp = timestamp
        addFrame(frame, delay: delay, to: destination)
      }
      return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
  }

  /// GIF, APNG and other animations ImageIO reads.
  private static func imageIOAnimatedGIF(from rawData: Data) -> Data? {
    guard let source = CGImageSourceCreateWithData(rawData as CFData, nil) else { return nil }
    let totalFrames = CGImageSourceGetCount(source)
    if totalFrames <= 1 { return nil }
    let output = NSMutableData()
    guard let destination = makeDestination(output, frameCount: totalFrames) else { return nil }
    for index in 0..<totalFrames {
      guard let frame = CGImageSourceCreateImageAtIndex(source, index, nil) else { return nil }
      addFrame(frame, delay: imageIODelay(source: source, index: index), to: destination)
    }
    return CGImageDestinationFinalize(destination) ? output as Data : nil
  }

  private static func makeDestination(_ output: NSMutableData, frameCount: Int) -> CGImageDestination? {
    guard let destination = CGImageDestinationCreateWithData(
      output as CFMutableData,
      "com.compuserve.gif" as CFString,
      frameCount,
      nil
    ) else {
      return nil
    }
    // Loop forever; per-frame palettes (no global colour map) reduce
    // pixelation and colour distortion.
    let properties = [
      kCGImagePropertyGIFDictionary as String: [
        kCGImagePropertyGIFLoopCount as String: 0,
        kCGImagePropertyGIFHasGlobalColorMap as String: false,
      ],
    ]
    CGImageDestinationSetProperties(destination, properties as CFDictionary)
    return destination
  }

  private static func addFrame(_ frame: CGImage, delay: Double, to destination: CGImageDestination) {
    // Zero or near-zero delays mean "as fast as possible"; players clamp
    // them to 0.1 s, as ImageIO reports them.
    let seconds = delay > 0.01 ? delay : 0.1
    let properties = [
      kCGImagePropertyGIFDictionary as String: [
        kCGImagePropertyGIFDelayTime as String: seconds,
        kCGImagePropertyGIFUnclampedDelayTime as String: seconds,
      ],
    ]
    CGImageDestinationAddImage(destination, frame, properties as CFDictionary)
  }

  /// The decoder reuses its buffer for the next frame, so the image gets a copy.
  private static func makeImage(_ pixels: UnsafeMutablePointer<UInt8>, width: Int, height: Int) -> CGImage? {
    let data = Data(bytes: pixels, count: width * height * 4) as CFData
    guard let provider = CGDataProvider(data: data) else { return nil }
    return CGImage(
      width: width,
      height: height,
      bitsPerComponent: 8,
      bitsPerPixel: 32,
      bytesPerRow: width * 4,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
      provider: provider,
      decode: nil,
      shouldInterpolate: true,
      intent: .defaultIntent
    )
  }

  private static func imageIODelay(source: CGImageSource, index: Int) -> Double {
    // WebP never reaches here (libwebp handles it), so only GIF and APNG
    // timing is read.
    if let sourceProps = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any] {
      for key in [kCGImagePropertyGIFDictionary, kCGImagePropertyPNGDictionary] {
        guard let props = sourceProps[key as String] as? [String: Any] else { continue }
        let delay = props[kCGImagePropertyGIFDelayTime as String]
          ?? props[kCGImagePropertyAPNGDelayTime as String]
        if let number = delay as? NSNumber, number.doubleValue > 0 {
          return number.doubleValue
        }
      }
    }
    return 0.1
  }
}
