import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers.dart';

void main() {
  late MemorySettingsStore store;
  late FakeSpeechService speech;

  Future<void> openSettings(WidgetTester tester) async {
    usePhoneSize(tester);
    store = MemorySettingsStore();
    speech = FakeSpeechService();
    await tester.pumpWidget(
      testApp(MemoryMatchRepository(), settingsStore: store, speech: speech),
    );
    await tester.pumpAndSettle();
    await tapKey(tester, 'homeSettings');
  }

  testWidgets('announcements can be tried and turned off', (tester) async {
    await openSettings(tester);
    await tapKey(tester, 'testSpeech');
    expect(speech.said, ['Hundertachtzig!']);
    speech.works = false;
    await tapKey(tester, 'testSpeech');
    expect(find.byType(SnackBar), findsOneWidget);

    await tapKey(tester, 'speech');
    expect(store.json!['speech'], isFalse);

    // The match is silent now.
    speech
      ..works = true
      ..said.clear();
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'homeNewGame');
    await tapKey(tester, 'startGame');
    await tapKey(tester, 'inputGrid');
    await throwOnGrid(tester, 'T20 T20 T20');
    expect(textOf(tester, 'lastTurn'), endsWith('180'));
    expect(speech.said, isEmpty);
  });

  testWidgets('thresholds of the detection', (tester) async {
    await openSettings(tester);
    expect(textOf(tester, 'confidenceLabel'), contains('70 %'));
    await tester.drag(
      find.byKey(const Key('confidence')),
      const Offset(300, 0),
    );
    await tester.pumpAndSettle();
    expect(textOf(tester, 'confidenceLabel'), contains('95 %'));
    expect(store.json!['vision'], {'minConfidence': 0.95});

    await tapKey(tester, 'advanced');
    for (final id in ['fov', 'change', 'noise', 'shift']) {
      await showKey(tester, id);
      final before = textOf(tester, '${id}Label');
      await tester.drag(find.byKey(Key(id)), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(textOf(tester, '${id}Label'), isNot(before));
    }
    expect(store.json!['vision'], {
      'minConfidence': 0.95,
      'hFovDegrees': 50.0,
      'minChangeThreshold': 3,
      'changeNoiseFactor': 3.0,
      'maxCameraShiftPx': 1.0,
    });
    await tapKey(tester, 'resetDetection');
    expect(store.json!['vision'], isEmpty);
    await showKey(tester, 'confidence');
    expect(
      textOf(tester, 'confidenceLabel'),
      contains('${(const VisionConfig().minConfidence * 100).round()} %'),
    );
  });

  testWidgets('licences are shown', (tester) async {
    await openSettings(tester);
    await showKey(tester, 'licenses');
    await tester.tap(find.byKey(const Key('licenses')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(LicensePage), findsOneWidget);
  });
}
