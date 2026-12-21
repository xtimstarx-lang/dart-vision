import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dartvision_app/platform/camera_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../fake_camera.dart';
import '../helpers.dart';

/// Opens the setup assistant from the start screen.
Future<void> openSetup(WidgetTester tester, FakeCameraService camera) async {
  usePhoneSize(tester);
  await tester.pumpWidget(testApp(MemoryMatchRepository(), camera: camera));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('homeCamera')));
  await settle(tester);
}

/// Lets futures, the page transition and the stats timer run. (The
/// progress spinner and periodic refresh never "settle".)
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Scrolls the main list until [finder] is built and visible.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    150,
    scrollable: find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .last,
  );
  await settle(tester);
}

Future<void> setLifecycle(
  WidgetTester tester,
  List<AppLifecycleState> states,
) async {
  for (final s in states) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  await settle(tester);
}

const toBackground = [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];
const toForeground = [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

void main() {
  testWidgets('asks for the camera after explaining why', (tester) async {
    final camera = FakeCameraService()..permission = CameraPermission.denied;
    await openSetup(tester, camera);

    expect(find.textContaining('nirgends hochgeladen'), findsOneWidget);
    expect(find.byKey(const Key('fakePreview')), findsNothing);
    expect(camera.handles, isEmpty);

    await tester.tap(find.byKey(const Key('allowCamera')));
    await settle(tester);
    expect(camera.requests, 1);
    expect(find.byKey(const Key('fakePreview')), findsOneWidget);
  });

  testWidgets('refused for good: settings, then re-check on return', (
    tester,
  ) async {
    final camera = FakeCameraService()
      ..permission = CameraPermission.permanentlyDenied;
    await openSetup(tester, camera);

    await tester.tap(find.byKey(const Key('openSettings')));
    await settle(tester);
    expect(camera.settingsOpened, 1);

    // The user allows the camera in the settings and comes back.
    camera.permission = CameraPermission.granted;
    await setLifecycle(tester, toBackground);
    await setLifecycle(tester, toForeground);
    expect(find.byKey(const Key('fakePreview')), findsOneWidget);
  });

  testWidgets('restricted camera and open errors are explained', (
    tester,
  ) async {
    final camera = FakeCameraService()
      ..permission = CameraPermission.restricted;
    await openSetup(tester, camera);
    expect(find.textContaining('gesperrt'), findsOneWidget);
  });

  testWidgets('an error offers a retry', (tester) async {
    final camera = FakeCameraService()..openError = NoBackCameraException();
    await openSetup(tester, camera);
    expect(find.textContaining('Keine Rückkamera'), findsOneWidget);

    camera.openError = null;
    await tester.tap(find.byKey(const Key('retryCamera')));
    await settle(tester);
    expect(find.byKey(const Key('fakePreview')), findsOneWidget);
  });

  testWidgets('steadiness follows the motion in the picture', (tester) async {
    final camera = FakeCameraService();
    await openSetup(tester, camera);

    final t = camera.handle.emitFrames(10, moving: true);
    await settle(tester);
    expect(find.text('Bewegung im Bild'), findsOneWidget);

    camera.handle.emitFrames(75, startMicros: t); // 2.5 s still
    await settle(tester);
    expect(find.text('Bild ist ruhig'), findsOneWidget);
  });

  testWidgets('the camera is released in the background and comes back', (
    tester,
  ) async {
    final camera = FakeCameraService();
    await openSetup(tester, camera);
    final first = camera.handle;

    await setLifecycle(tester, toBackground);
    expect(first.closed, isTrue);
    expect(find.text('Kamera pausiert'), findsOneWidget);

    await setLifecycle(tester, toForeground);
    expect(camera.handles, hasLength(2));
    expect(camera.handle.closed, isFalse);
    expect(find.byKey(const Key('fakePreview')), findsOneWidget);
  });

  testWidgets('debug screen shares the camera and shows the figures', (
    tester,
  ) async {
    final camera = FakeCameraService();
    await openSetup(tester, camera);

    await tester.tap(find.byKey(const Key('openDebug')));
    await settle(tester);
    expect(camera.handles, hasLength(1)); // same camera, not reopened

    camera.handle.emitFrames(60, moving: true);
    await settle(tester);
    final fps = tester.widget<Text>(find.byKey(const Key('debugProcessedFps')));
    expect(double.parse(fps.data!), closeTo(30, 1));
    expect(find.text('fake', skipOffstage: false), findsNothing);
    expect(find.text('640 × 360'), findsOneWidget); // preview
    // Frames arrive in sensor orientation and are turned for the screen.
    expect(textOf(tester, 'debugFrame'), '320 × 180 / 90°');
    expect(textOf(tester, 'debugExposure'), 'automatisch');

    // Leaving the debug screen keeps the camera for the setup assistant.
    await tester.tap(find.byTooltip('Zurück'));
    await settle(tester);
    expect(camera.handle.closed, isFalse);

    // Leaving the assistant releases it.
    await tester.tap(find.byTooltip('Zurück'));
    await settle(tester);
    expect(camera.handle.closed, isTrue);
  });

  testWidgets('continue needs the board check', (tester) async {
    final camera = FakeCameraService();
    await openSetup(tester, camera);
    final button = find.byKey(const Key('toCalibration'));
    await scrollTo(tester, button);
    expect(tester.widget<ButtonStyleButton>(button).onPressed, isNull);

    await scrollTo(tester, find.byKey(const Key('boardVisible')));
    await tester.tap(find.byKey(const Key('boardVisible')));
    await settle(tester);
    await scrollTo(tester, button);
    expect(tester.widget<ButtonStyleButton>(button).onPressed, isNotNull);
    await tester.tap(button);
    await settle(tester);
    expect(find.text('Kalibrieren'), findsOne);
    expect(find.text('Bild wird eingefroren …'), findsOne);
  });

  testWidgets('the setup guide opens from the assistant', (tester) async {
    await openSetup(tester, FakeCameraService());
    final link = find.byKey(const Key('openGuide'));
    await scrollTo(tester, link);
    await tester.tap(link);
    await settle(tester);
    expect(find.text('Aufbauanleitung'), findsOneWidget);
    expect(find.text('1. Platz'), findsOneWidget);
  });

  test('synthetic frames are recognised as moving by the core pipeline', () {
    // Guards the assumption the widget tests above rely on.
    final h = FakeCameraHandle();
    final pipeline = VisionPipeline();
    final results = <PipelineResult>[];
    h.startFrames((f) {
      results.add(
        pipeline.process(
          GrayFrame(
            width: f.width,
            height: f.height,
            bytes: f.bytes,
            stride: f.bytesPerRow,
            timestampMicros: f.timestampMicros,
          ),
        ),
      );
    });
    h.emitFrames(5, moving: true);
    expect(results.skip(1).every((r) => r.motion.isMoving), isTrue);
  });
}
