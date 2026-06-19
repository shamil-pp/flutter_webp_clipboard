import 'dart:io';

import 'package:flutter/services.dart';

class FlutterImageClipboard {
  static const platform = MethodChannel('clipboard_image');

  Future<void> copyImageToClipboard(File imageFile,
      {bool isAnimated = false}) async {
    try {
      await platform.invokeMethod('copyImageToClipboard', {
        'path': imageFile.path,
        'isAnimated':
            isAnimated, // only used on swift code. received stickers has incorrect animated status knowledge. but its not issue because ios app doesnt have received feature
      });
    } on PlatformException catch (e) {
      print("Failed to copy image to clipboard: ${e.message}");
    }
  }
}
