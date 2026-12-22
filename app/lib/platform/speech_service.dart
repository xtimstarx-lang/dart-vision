import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reads texts aloud.
abstract interface class SpeechService {
  /// Speaks [text] in German after whatever is being said. Returns `false`
  /// if the phone cannot speak German.
  Future<bool> speak(String text);

  /// Stops speaking.
  Future<void> stop();
}

/// Uses the voice of the phone (Android `TextToSpeech`, iOS
/// `AVSpeechSynthesizer`) through a small channel of our own; the native
/// side is in `MainActivity.kt` and `AppDelegate.swift`. Works offline.
class PlatformSpeechService implements SpeechService {
  /// Creates the service.
  const PlatformSpeechService();

  /// Channel shared with the native side.
  static const channel = MethodChannel('at.dartvision/speech');

  @override
  Future<bool> speak(String text) async {
    try {
      return await channel.invokeMethod<bool>('speak', text) ?? false;
    } on Exception catch (e) {
      appLog.warning('speech', 'Sprachausgabe nicht möglich', e);
      return false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await channel.invokeMethod<void>('stop');
    } on Exception catch (e) {
      appLog.warning('speech', 'Sprachausgabe nicht anzuhalten', e);
    }
  }
}

/// The speech output; tests replace it with a recorder.
final speechServiceProvider = Provider<SpeechService>(
  (ref) => const PlatformSpeechService(),
);
