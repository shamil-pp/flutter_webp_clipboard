## Unreleased

- Add reusable iOS sticker preparation for static PNG and animated GIF
  transfers.
- Share the same native encoders between clipboard and drag-and-drop callers.
- Support Swift Package Manager on iOS (CocoaPods still works).
- Decode animated WebP with libwebp's animation decoder instead of ImageIO,
  which re-decoded every frame from the first: copying a 100-frame sticker
  dropped from ~9 s to well under a second, with byte-identical GIF output.

## 1.0.0

Upload file from the gallery and copy the file to clipboard.
