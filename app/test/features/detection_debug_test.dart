import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'camera_test.dart' show scrollTo, settle;
import 'game_detection_test.dart' show DetectionRig;

void main() {
  testWidgets('the debug view shows how a dart was found', (tester) async {
    final rig = DetectionRig(tester);
    await rig.openMatch();
    await tester.tap(find.byTooltip('Zurück'));
    await settle(tester);
    await rig.tap('homeCamera');
    await rig.film(rig.play.quiet(0.3));
    await rig.tap('openDebug');
    await rig.tap('debugStartDetection');
    await rig.film(rig.play.quiet(1));
    expect(find.text('waiting'), findsOneWidget);
    expect(find.textContaining('Noch kein Vergleich'), findsOneWidget);

    // Decoding the picture needs real time.
    await tester.runAsync(() async {
      for (final f in [
        ...rig.play.throwDart(SyntheticDart(BoardPoint.polar(103, 1))),
        ...rig.play.quiet(0.8),
      ]) {
        rig.camera.handle.emit(f);
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await settle(tester);
    expect(find.byKey(const Key('debugPicture')), findsOneWidget);
    expect(find.textContaining('T20 · '), findsOneWidget);
    expect(find.text('darts'), findsOneWidget);
    await scrollTo(tester, find.byKey(const Key('debugMask')));
    await tester.tap(find.byKey(const Key('debugMask')));
    await settle(tester);

    // Leaving the screen ends the detection it started.
    expect(rig.processors.last.detector, isNotNull);
    await tester.tap(find.byTooltip('Zurück'));
    await settle(tester);
    expect(rig.processors.last.detector, isNull);
  });
}
