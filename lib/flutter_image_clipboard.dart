import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class FlutterImageClipboard {
  static const platform = MethodChannel('clipboard_image');

  Future<void> copyImageToClipboard(
    File imageFile, {
    bool isAnimated = false,
  }) async {
    try {
      await platform.invokeMethod('copyImageToClipboard', {
        'path': imageFile.path,
        'isAnimated':
            isAnimated, // only used on swift code. received stickers has incorrect animated status knowledge. but its not issue because ios app doesnt have received feature
      });
    } on PlatformException catch (e) {
      debugPrint('Failed to copy image to clipboard: ${e.message}');
    }
  }

  /// Prepares sticker bytes for an iOS cross-app transfer.
  ///
  /// Static images become PNG files with a transparent border. Animated WebP
  /// images become animated GIF files while retaining their frame timings.
  Future<Uint8List> prepareStickerForTransfer(
    Uint8List imageBytes, {
    required bool isAnimated,
  }) async {
    final result = await platform.invokeMethod<Uint8List>(
      'prepareStickerForTransfer',
      <String, Object>{'bytes': imageBytes, 'isAnimated': isAnimated},
    );
    if (result == null || result.isEmpty) {
      throw const FormatException('Unable to prepare sticker for transfer');
    }
    return result;
  }
}
