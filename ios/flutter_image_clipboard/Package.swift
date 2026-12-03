// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "flutter_image_clipboard",
    platforms: [
        .iOS("13.0")
    ],
    products: [
        .library(name: "flutter-image-clipboard", targets: ["flutter_image_clipboard"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        // Animated WebP decoding (StickerGIFEncoder). Same libwebp the
        // CocoaPods build gets from the `libwebp` pod.
        .package(url: "https://github.com/SDWebImage/libwebp-Xcode.git", from: "1.5.0"),
    ],
    targets: [
        .target(
            name: "flutter_image_clipboard",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "libwebp", package: "libwebp-Xcode"),
            ]
        )
    ]
)
