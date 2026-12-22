import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dartvision_app/features/calibration/calibration_painter.dart';
import 'package:dartvision_app/platform/frame_processor.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../fake_camera.dart';
import '../helpers.dart';
import 'camera_test.dart'
    show scrollTo, setLifecycle, settle, toBackground, toForeground;

/// Where a SYNTHETIC board seen straight from the front lies in the fake
/// 320 × 180 frames: centre (160, 90), 0.45 px per mm.
ImagePoint boardToFrame(BoardPoint p) =>
    ImagePoint(160 + 0.45 * p.x, 90 - 0.45 * p.y);

final rim = [for (final p in CalibrationTargets.rimPoints()) boardToFrame(p)];
final bull = boardToFrame(CalibrationTargets.bull);

class Rig {
  Rig(this.tester);

  final WidgetTester tester;
  final camera = FakeCameraService();
  final store = MemoryCalibrationStore();
  final orientation = RecordingOrientation();
  final processors = <InlineFrameProcessor>[];
  int _t = 0;

  Future<void> openSetup() async {
    usePhoneSize(tester);
    await tester.pumpWidget(
      testApp(
        MemoryMatchRepository(),
        camera: camera,
        calibrations: store,
        orientation: orientation,
        processors: processors,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('homeCamera')));
    await settle(tester);
    await frames(5);
  }

  Future<void> frames(int n) async {
    _t = camera.handle.emitFrames(n, startMicros: _t);
    await settle(tester);
  }

  /// From the setup assistant to the calibration with a frozen picture.
  Future<void> openCalibration() async {
    await scrollTo(tester, find.byKey(const Key('boardVisible')));
    await tester.tap(find.byKey(const Key('boardVisible')));
    await settle(tester);
    await goToCalibration();
  }

  Future<void> goToCalibration() async {
    final button = find.byKey(const Key('toCalibration'));
    await scrollTo(tester, button);
    await tester.tap(button);
    await settle(tester);
    await frames(1);
  }

  Finder get picture => find.byKey(const Key('calibrationImage'));

  /// Screen position of a frame pixel (the frame is turned a quarter turn
  /// clockwise for the portrait screen: 180 × 320).
  Offset screenOf(ImagePoint p) {
    final topLeft = tester.getTopLeft(picture);
    final size = tester.getSize(picture);
    final d = const DisplayRotation(1, 320, 180).toDisplay(p);
    return topLeft + Offset(d.x * size.width / 180, d.y * size.height / 320);
  }

  Future<void> tapFrame(ImagePoint p) async {
    await tester.tapAt(screenOf(p));
    await tester.pump();
  }

  CalibrationPainter get painter =>
      tester
              .widget<CustomPaint>(
                find.descendant(
                  of: picture,
                  matching: find.byType(CustomPaint),
                ),
              )
              .painter!
          as CalibrationPainter;

  String get instruction => tester
      .widget<Text>(find.byKey(const Key('calibrationInstruction')))
      .data!;

  bool get canConfirm =>
      tester
          .widget<ButtonStyleButton>(
            find.byKey(const Key('calibrationConfirm')),
          )
          .onPressed !=
      null;
}

void main() {
  testWidgets('calibrating on a frozen picture with a bull check', (
    tester,
  ) async {
    final rig = Rig(tester);
    await rig.openSetup();
    expect(rig.orientation.calls, [
      [DeviceOrientation.portraitUp],
    ]);
    await rig.openCalibration();

    expect(find.text('Kalibrieren'), findsOneWidget);
    expect(rig.instruction, contains('K1'));
    expect(rig.instruction, contains('zwischen 20 und 1'));
    expect(rig.canConfirm, isFalse);

    for (var i = 0; i < 4; i++) {
      await rig.tapFrame(rim[i]);
      if (i < 3) expect(rig.instruction, contains('K${i + 2}'));
    }
    expect(rig.canConfirm, isTrue);
    expect(rig.painter.wires, isNotNull);
    expect(rig.instruction, contains('Bullmitte'));
    for (var i = 0; i < 4; i++) {
      expect(rig.painter.points[i].distanceTo(rim[i]), lessThan(0.5));
    }

    await rig.tapFrame(bull);
    expect(
      tester.widget<Text>(find.byKey(const Key('bullCheck'))).data,
      startsWith('Bullmitte passt'),
    );

    await tester.tap(find.byKey(const Key('calibrationConfirm')));
    await settle(tester);

    // Back in the assistant: saved, wire model live, exposure locked,
    // motion only on the board.
    expect(rig.store.saves, 1);
    // To notice later that the phone was moved.
    expect(rig.store.json!['anchors'], isNotNull);
    final saved = await rig.store.load();
    expect(saved!.points, hasLength(5));
    expect(saved.matchesImage(320, 180), isTrue);
    expect(find.text('Kalibrierung gespeichert.'), findsOneWidget);
    expect(find.byKey(const Key('calibratedCard')), findsOneWidget);
    // (The preview is scrolled out of view but still built.)
    expect(
      find.byKey(const Key('wireOverlay'), skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Belichtung und Fokus sind gesperrt.'), findsOneWidget);
    expect(rig.camera.handle.locked, isTrue);
    expect(rig.processors.last.region, isNotNull);
    expect(rig.camera.handles, hasLength(1)); // one camera for both screens

    // Leaving the assistant releases the camera and the portrait lock.
    await tester.tap(find.byTooltip('Zurück'));
    await settle(tester);
    expect(rig.camera.handle.closed, isTrue);
    expect(rig.orientation.calls.last, isEmpty);
  });

  testWidgets('wrong order is reported, points can be fixed', (tester) async {
    final rig = Rig(tester);
    await rig.openSetup();
    await rig.openCalibration();

    // Counter-clockwise: K1, K4, K3, K2.
    for (final i in [0, 3, 2, 1]) {
      await rig.tapFrame(rim[i]);
    }
    expect(find.byKey(const Key('issue_notClockwise')), findsOneWidget);
    expect(rig.instruction, contains('Ziehe die Punkte'));
    expect(rig.canConfirm, isFalse);

    await tester.tap(find.byKey(const Key('calibrationClear')));
    await tester.pump();
    expect(rig.painter.points, isEmpty);
    expect(rig.instruction, contains('K1'));

    // K2 tapped 25 px too far right, the rest right; the bull reveals it.
    await rig.tapFrame(rim[0]);
    await rig.tapFrame(ImagePoint(rim[1].x + 25, rim[1].y));
    await rig.tapFrame(rim[2]);
    await rig.tapFrame(rim[3]);
    await rig.tapFrame(bull);
    expect(
      tester.widget<Text>(find.byKey(const Key('bullCheck'))).data,
      contains('ungenau'),
    );

    // Drag K2 back; the magnifier follows the finger.
    final wrong = rig.screenOf(ImagePoint(rim[1].x + 25, rim[1].y));
    final way = rig.screenOf(rim[1]) - wrong;
    final gesture = await tester.startGesture(wrong);
    await tester.pump();
    await gesture.moveBy(way / 2);
    await tester.pump();
    await gesture.moveBy(way / 2);
    await tester.pump();
    expect(find.byKey(const Key('calibrationMagnifier')), findsOneWidget);
    await gesture.up();
    await tester.pump();
    expect(find.byKey(const Key('calibrationMagnifier')), findsNothing);
    expect(rig.painter.points[1].distanceTo(rim[1]), lessThan(1));
    expect(
      tester.widget<Text>(find.byKey(const Key('bullCheck'))).data,
      startsWith('Bullmitte passt'),
    );

    // Tapping a point selects it and shows it magnified; arrows move it by
    // one frame pixel in screen direction.
    await rig.tapFrame(rim[3]);
    expect(rig.painter.selected, 3);
    expect(find.byKey(const Key('calibrationMagnifier')), findsOneWidget);
    final before = rig.painter.points[3];
    await tester.tap(find.byKey(const Key('nudgeRight')));
    await tester.pump();
    // Screen right is frame "up" for a quarter turn: y − 1.
    final after = rig.painter.points[3];
    expect(after.x, closeTo(before.x, 1e-9));
    expect(after.y, closeTo(before.y - 1, 1e-9));
    await tester.tap(find.byKey(const Key('nudgeUp')));
    await tester.tap(find.byKey(const Key('nudgeLeft')));
    await tester.tap(find.byKey(const Key('nudgeDown')));
    await tester.pump();
    expect(rig.painter.points[3].distanceTo(before), lessThan(1e-9));

    // Undo removes the bull, a new picture keeps the points.
    await tester.tap(find.byKey(const Key('calibrationUndo')));
    await tester.pump();
    expect(rig.painter.points, hasLength(4));
    expect(find.byKey(const Key('bullCheck')), findsNothing);
    await tester.tap(find.byKey(const Key('calibrationRefreeze')));
    await rig.frames(1);
    expect(rig.painter.points, hasLength(4));
    expect(rig.canConfirm, isTrue);
  });

  testWidgets('the last calibration is offered and can be used', (
    tester,
  ) async {
    final rig = Rig(tester);
    final c = Calibration.compute(
      [...rim, bull],
      imageWidth: 320,
      imageHeight: 180,
      now: DateTime(2026, 12, 21, 18, 30),
    ).calibration!;
    rig.store.json = c.toJson();
    await rig.openSetup();

    expect(find.byKey(const Key('lastCalibrationCard')), findsOneWidget);
    expect(find.textContaining('21.12.2026'), findsOneWidget);
    expect(find.byKey(const Key('wireOverlay')), findsOneWidget);
    expect(rig.camera.handle.locked, isFalse);

    await scrollTo(tester, find.byKey(const Key('useLastCalibration')));
    await tester.tap(find.byKey(const Key('useLastCalibration')));
    await settle(tester);
    expect(find.byKey(const Key('calibratedCard')), findsOneWidget);
    expect(find.byKey(const Key('lastCalibrationCard')), findsNothing);
    expect(rig.camera.handle.locked, isTrue);
    expect(rig.processors.last.region, isNotNull);

    // After the background the camera restarts locked, with the wire model.
    await setLifecycle(tester, toBackground);
    await setLifecycle(tester, toForeground);
    await rig.frames(3);
    expect(rig.camera.handles, hasLength(2));
    expect(rig.camera.handle.locked, isTrue);
    expect(rig.processors.last.region, isNotNull);
    expect(find.byKey(const Key('wireOverlay')), findsOneWidget);

    // Calibrating again first lets exposure and focus follow the light.
    await rig.goToCalibration();
    expect(rig.camera.handle.locked, isFalse);
    expect(rig.processors.last.region, isNull);
    await tester.tap(find.byTooltip('Zurück'));
    await settle(tester);
    // Not confirmed: the saved one is offered again.
    expect(
      find.byKey(const Key('lastCalibrationCard'), skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets('a calibration for another frame size is not offered', (
    tester,
  ) async {
    final rig = Rig(tester);
    rig.store.json = Calibration.compute(
      [for (final p in rim) p.scaled(4)],
      imageWidth: 1280,
      imageHeight: 720,
    ).calibration!.toJson();
    await rig.openSetup();
    expect(find.byKey(const Key('lastCalibrationCard')), findsNothing);
    expect(find.byKey(const Key('wireOverlay')), findsNothing);
  });

  testWidgets('a camera without exposure lock says so', (tester) async {
    final rig = Rig(tester);
    rig.store.json = Calibration.compute(
      rim,
      imageWidth: 320,
      imageHeight: 180,
    ).calibration!.toJson();
    await rig.openSetup();
    rig.camera.handle.canLock = false;
    await scrollTo(tester, find.byKey(const Key('useLastCalibration')));
    await tester.tap(find.byKey(const Key('useLastCalibration')));
    await settle(tester);
    expect(find.textContaining('ließen sich nicht sperren'), findsOneWidget);
  });

  testWidgets('the picture is frozen again after the app was away', (
    tester,
  ) async {
    final rig = Rig(tester);
    await rig.openSetup();
    await scrollTo(tester, find.byKey(const Key('boardVisible')));
    await tester.tap(find.byKey(const Key('boardVisible')));
    await settle(tester);
    final button = find.byKey(const Key('toCalibration'));
    await scrollTo(tester, button);
    await tester.tap(button);
    await settle(tester);
    expect(find.text('Bild wird eingefroren …'), findsOneWidget);

    // Away before a frame arrived: the pending picture is dropped.
    await setLifecycle(tester, toBackground);
    expect(find.text('Kamera pausiert'), findsOneWidget);
    await setLifecycle(tester, toForeground);
    await rig.frames(1);
    expect(rig.picture, findsOneWidget);
    expect(rig.instruction, contains('K1'));
  });
}
