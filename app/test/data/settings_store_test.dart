import 'dart:convert';
import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dartvision_app/data/settings_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late SettingsStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('settings');
    store = SettingsStore(File('${dir.path}/docs/settings.json'));
  });
  tearDown(() => dir.delete(recursive: true));

  test('defaults without a file or with an unreadable one', () async {
    final fresh = await store.load();
    expect(fresh.speech, isTrue);
    expect(fresh.cameraInput, isFalse);
    expect(fresh.vision, const VisionConfig());

    await store.file.create(recursive: true);
    await store.file.writeAsString('{"speech": fal');
    expect((await store.load()).speech, isTrue);
  });

  test('changes are saved; only changed thresholds are written', () async {
    final container = ProviderContainer(
      overrides: [settingsStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    container.read(settingsProvider.notifier)
      ..setSpeech(false)
      ..setCameraInput(true)
      ..setVision(const VisionConfig(hFovDegrees: 72));
    while (!store.file.existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }

    final json = jsonDecode(await store.file.readAsString()) as Map;
    expect(json['vision'], {'hFovDegrees': 72.0});
    final again = await store.load();
    expect(again.speech, isFalse);
    expect(again.cameraInput, isTrue);
    expect(again.vision, const VisionConfig(hFovDegrees: 72));
  });
}
