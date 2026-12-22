import 'package:dartvision_app/platform/speech_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const speech = PlatformSpeechService();
  tearDown(
    () =>
        messenger.setMockMethodCallHandler(PlatformSpeechService.channel, null),
  );

  test('passes texts to the phone', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(PlatformSpeechService.channel, (
      call,
    ) async {
      calls.add(call);
      return call.method == 'speak' ? true : null;
    });
    expect(await speech.speak('26. Rest 475.'), isTrue);
    await speech.stop();
    expect(calls.map((c) => (c.method, c.arguments)), [
      ('speak', '26. Rest 475.'),
      ('stop', null),
    ]);
  });

  test('a phone without a voice does not stop the game', () async {
    expect(await speech.speak('26'), isFalse); // no native side
    await speech.stop();
    messenger.setMockMethodCallHandler(
      PlatformSpeechService.channel,
      (_) => throw PlatformException(code: 'tts'),
    );
    expect(await speech.speak('26'), isFalse);
  });
}
