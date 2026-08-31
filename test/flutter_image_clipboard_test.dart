import 'package:flutter/services.dart';
import 'package:flutter_image_clipboard/flutter_image_clipboard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('clipboard_image');

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'prepareStickerForTransfer forwards bytes and animation status',
    () async {
      final source = Uint8List.fromList(<int>[1, 2, 3]);
      final prepared = Uint8List.fromList(<int>[4, 5, 6]);
      MethodCall? receivedCall;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        receivedCall = call;
        return prepared;
      });

      final result = await FlutterImageClipboard().prepareStickerForTransfer(
        source,
        isAnimated: true,
      );

      expect(receivedCall?.method, 'prepareStickerForTransfer');
      expect(receivedCall?.arguments, <String, Object>{
        'bytes': source,
        'isAnimated': true,
      });
      expect(result, prepared);
    },
  );
}
