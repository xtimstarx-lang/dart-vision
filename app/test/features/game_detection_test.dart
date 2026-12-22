import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';
import 'package:dartvision_app/data/calibration_store.dart';
import 'package:dartvision_app/data/match_repository.dart';
import 'package:dartvision_app/data/settings_store.dart';
import 'package:dartvision_app/features/calibration/calibration_controller.dart';
import 'package:dartvision_app/platform/frame_processor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../fake_camera.dart';
import '../helpers.dart';
import 'camera_test.dart'
    show scrollTo, setLifecycle, settle, toBackground, toForeground;

final _board = SyntheticBoard(SyntheticCamera.placed());

/// A match with camera input: the fake camera films a SYNTHETIC board.
class DetectionRig {
  DetectionRig(this.tester);

  final WidgetTester tester;
  final camera = FakeCameraService();
  final repo = MemoryMatchRepository();
  final speech = FakeSpeechService();
  final processors = <InlineFrameProcessor>[];
  SyntheticPlay play = SyntheticPlay(_board);

  ThrowDetector get detector => processors.last.detector!;

  Future<void> openMatch({
    String startScore = '501',
    VisionConfig vision = const VisionConfig(),
    bool calibrated = true,
  }) async {
    usePhoneSize(tester);
    await tester.pumpWidget(
      testApp(
        repo,
        camera: camera,
        processors: processors,
        speech: speech,
        calibrations: MemoryCalibrationStore(
          _board.calibration.withAnchors(_board.render()).toJson(),
        ),
        settings: AppSettings(cameraInput: true, vision: vision),
      ),
    );
    await tester.pumpAndSettle();
    if (calibrated) await calibrate();
    await tapKey(tester, 'homeNewGame');
    if (startScore != '501') await tapText(tester, startScore);
    await showKey(tester, 'startGame');
    await tester.tap(find.byKey(const Key('startGame')));
    await settle(tester);
  }

  /// Uses the saved calibration, like the button in the setup assistant.
  Future<void> calibrate() async {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    container
        .read(calibrationProvider.notifier)
        .use((await container.read(savedCalibrationProvider.future))!);
    await tester.pump();
  }

  /// Shows [frames] to the camera and lets the screen follow.
  Future<void> film(Iterable<GrayFrame> frames) async {
    for (final f in frames) {
      camera.handle.emit(f);
    }
    await settle(tester);
  }

  Future<void> throwDart(SyntheticDart dart) =>
      film([...play.throwDart(dart), ...play.quiet(0.8)]);

  /// Confirms the empty board and lets the app learn it.
  Future<void> begin() async {
    await film(play.quiet(0.2));
    await tap('boardEmpty');
    await film(play.quiet(1));
  }

  Future<void> tap(String key) async {
    await scrollTo(tester, find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await settle(tester);
  }

  /// Text of slot [i] of the current turn.
  Iterable<String?> slot(int i) => tester
      .widgetList<Text>(
        find.descendant(
          of: find.byKey(Key('slot$i')),
          matching: find.byType(Text),
        ),
      )
      .skip(1)
      .map((t) => t.data);
}

void main() {
  final t20 = SyntheticDart(BoardPoint.polar(103, 1));
  final otherT20 = SyntheticDart(BoardPoint.polar(102, 354), tiltDegrees: 3);
  final s5 = SyntheticDart(BoardPoint.polar(130, 341), tiltDegrees: 6);
  final d16 = SyntheticDart(
    BoardPoint.polar(166, 235),
    tiltDegrees: 4,
    tiltTowards: 20,
    style: DartStyle.medium,
  );

  testWidgets('a turn is scored by the camera alone', (tester) async {
    final rig = DetectionRig(tester);
    await rig.openMatch();
    expect(find.byKey(const Key('cameraPanel')), findsOneWidget);
    expect(find.textContaining('Sind alle Pfeile'), findsOneWidget);
    await rig.film(rig.play.quiet(0.2));
    expect(find.byKey(const Key('gameOverlay')), findsOneWidget);
    // Nothing counts before the player confirms the empty board.
    expect(rig.processors.last.detector, isNull);

    await rig.tap('boardEmpty');
    expect(textOf(tester, 'detectionStatus'), contains('gelernt'));
    await rig.film(rig.play.quiet(1));
    expect(textOf(tester, 'detectionStatus'), 'Bereit für Dart 1');

    await rig.throwDart(t20);
    expect(rig.slot(0), ['T20']);
    expect(textOf(tester, 'detectionStatus'), 'Bereit für Dart 2');
    expect(textOf(tester, 'activeRemaining'), '441');

    // Bounce-out: counts as a dart only when the player says so.
    await rig.film([...rig.play.bounceOut(), ...rig.play.quiet(0.8)]);
    expect(textOf(tester, 'detectionNotice'), contains('Abgeprallt'));
    expect(textOf(tester, 'detectionStatus'), 'Bereit für Dart 2');
    await rig.tap('miss');
    expect(textOf(tester, 'detectionStatus'), 'Bereit für Dart 3');

    await rig.throwDart(s5);
    expect(textOf(tester, 'detectionStatus'), 'Bitte alle Pfeile ziehen');
    expect(textOf(tester, 'lastTurn'), 'Letzte Aufnahme Spieler 1: 65');
    expect(rig.speech.said, ['65. Rest 436.']);

    // One dart is forgotten in the board, then pulled.
    await rig.film([...rig.play.pull(leave: 1), ...rig.play.quiet(1)]);
    expect(textOf(tester, 'detectionNotice'), contains('stecken noch'));
    expect(rig.speech.said.last, 'Bitte alle Pfeile ziehen');
    await rig.film([...rig.play.pull(), ...rig.play.quiet(1)]);
    expect(textOf(tester, 'detectionStatus'), 'Bereit für Dart 1');
    expect(find.byKey(const Key('detectionNotice')), findsNothing);

    // The stored match knows how the darts were found.
    final darts = storedDarts(rig.repo);
    expect(darts.map((d) => d.source), [
      DartSource.classic,
      DartSource.manual,
      DartSource.classic,
    ]);
    expect(darts.first.prediction!.field.label, 'T20');
    expect(darts.first.prediction!.latencyMs, lessThan(1000));
    expect(darts.first.point!.distanceTo(t20.tip), lessThan(2));
  });

  testWidgets('pulling early ends the turn; undo brings it back', (
    tester,
  ) async {
    final rig = DetectionRig(tester);
    await rig.openMatch();
    await rig.begin();
    await rig.throwDart(d16);
    expect(rig.slot(0).single, startsWith('D16'));
    await rig.film([...rig.play.pull(), ...rig.play.quiet(1)]);
    expect(textOf(tester, 'detectionNotice'), contains('Aufnahme beendet'));
    expect(textOf(tester, 'lastTurn'), 'Letzte Aufnahme Spieler 1: 32');
    expect(rig.speech.said, ['32. Rest 469.']);
    expect(rig.detector.automaton.dartsInTurn, 0);

    // Undo: the turn goes on with its second dart.
    await rig.tap('undo');
    expect(textOf(tester, 'activeRemaining'), '469');
    expect(rig.detector.automaton.dartsInTurn, 1);
    await rig.throwDart(t20);
    expect(rig.slot(1), ['T20']);
  });

  testWidgets('a bust ends the turn, the next darts wait for the pull', (
    tester,
  ) async {
    final rig = DetectionRig(tester);
    await rig.openMatch(startScore: '301');
    await rig.begin();
    // Without looking at the board, in camera mode with the plus sign.
    for (final d in ['T20', 'T20', 'T20', 'S1', 'S1', 'S1']) {
      final plus = find.byIcon(Icons.add);
      await scrollTo(tester, plus);
      await tester.tap(plus);
      await tester.pumpAndSettle();
      await throwOnGrid(tester, d, within: find.byType(BottomSheet));
      await settle(tester);
    }
    expect(textOf(tester, 'activeRemaining'), '121');
    expect(textOf(tester, 'detectionStatus'), 'Bereit für Dart 1');

    // 121 – 60 – 60 = 1: bust with double out.
    await rig.throwDart(t20);
    expect(textOf(tester, 'activeRemaining'), '61');
    await rig.throwDart(otherT20);
    expect(textOf(tester, 'lastTurn'), 'Letzte Aufnahme Spieler 1: Überworfen');
    expect(rig.speech.said.last, 'Überworfen. Rest 121.');
    expect(textOf(tester, 'detectionStatus'), 'Bitte alle Pfeile ziehen');
    // A dart thrown before the pull does not count.
    await rig.throwDart(s5);
    expect(textOf(tester, 'activeRemaining'), '298');
    await rig.film([...rig.play.pull(), ...rig.play.quiet(1)]);
    expect(textOf(tester, 'detectionStatus'), 'Bereit für Dart 1');
    await rig.throwDart(s5);
    expect(textOf(tester, 'activeRemaining'), '293');
  });

  testWidgets('uncertain darts are marked until checked', (tester) async {
    final rig = DetectionRig(tester);
    // Everything below certainty counts as uncertain.
    await rig.openMatch(vision: const VisionConfig(minConfidence: 1.01));
    await rig.begin();
    await rig.throwDart(t20);
    expect(find.byKey(const Key('uncertain0')), findsOneWidget);
    expect(rig.slot(0), ['T20?']);

    await rig.tap('slot0');
    await tester.pumpAndSettle();
    await throwOnGrid(tester, 'S20', within: find.byType(BottomSheet));
    await settle(tester);
    expect(find.byKey(const Key('uncertain0')), findsNothing);
    expect(rig.slot(0), ['S20']);
    // The prediction stays for the evaluation.
    final dart = storedDarts(rig.repo).single;
    expect(dart.field.label, 'S20');
    expect(dart.prediction!.field.label, 'T20');
    // The detection still waits for the second dart.
    expect(rig.detector.automaton.dartsInTurn, 1);
  });

  testWidgets('a knocked phone is reported; the hint can be hidden', (
    tester,
  ) async {
    final rig = DetectionRig(tester);
    await rig.openMatch();
    await rig.begin();
    await rig.throwDart(t20);
    Iterable<GrayFrame> slipped(double x, double y, int frames) sync* {
      for (var i = 0; i < frames; i++) {
        yield _board.render(
          darts: rig.play.darts,
          shift: (x, y),
          timestampMicros: rig.play.now + i * 66667,
        );
      }
    }

    await rig.film(slipped(4, 3, 30));
    expect(find.byKey(const Key('cameraMoved')), findsOneWidget);
    expect(rig.speech.said, ['Handy bewegt? Bitte neu kalibrieren.']);
    expect(rig.slot(0), ['T20']);
    await rig.tap('dismissMoved');
    expect(find.byKey(const Key('cameraMoved')), findsNothing);
  });

  testWidgets('somebody stands in front of the board for long', (tester) async {
    final rig = DetectionRig(tester);
    await rig.openMatch();
    await rig.begin();
    await rig.film([...rig.play.hand(0.4), ...rig.play.restingHand(3)]);
    expect(textOf(tester, 'detectionStatus'), contains('verdeckt'));
    expect(find.byKey(const Key('cameraMoved')), findsNothing);
    await rig.film(rig.play.restingHand(8));
    expect(find.byKey(const Key('cameraMoved')), findsOneWidget);
    // It was not the phone after all.
    await rig.film(rig.play.quiet(1));
    expect(find.byKey(const Key('cameraMoved')), findsNothing);
    expect(textOf(tester, 'detectionStatus'), 'Bereit für Dart 1');
  });

  testWidgets('the darts are remembered while the app is in the background', (
    tester,
  ) async {
    final rig = DetectionRig(tester);
    await rig.openMatch();
    await rig.begin();
    await rig.throwDart(t20);
    await setLifecycle(tester, toBackground);
    expect(rig.camera.handle.closed, isTrue);
    await setLifecycle(tester, toForeground);
    expect(rig.camera.handles, hasLength(2));
    expect(rig.processors, hasLength(1));
    await rig.film(rig.play.quiet(1));
    expect(textOf(tester, 'detectionStatus'), 'Bereit für Dart 2');
    await rig.throwDart(s5);
    expect(rig.slot(1), ['S5']);
    expect(rig.slot(0), ['T20']);
  });

  testWidgets('without a calibration the panel leads to the setup', (
    tester,
  ) async {
    final rig = DetectionRig(tester);
    await rig.openMatch(calibrated: false);
    expect(find.textContaining('letzte Kalibrierung'), findsOneWidget);
    await rig.tap('gameToCameraSetup');
    await rig.film(rig.play.quiet(0.3));
    await scrollTo(tester, find.byKey(const Key('useLastCalibration')));
    expect(find.byKey(const Key('useLastCalibration')), findsOneWidget);
  });

  testWidgets('input by hand needs no camera', (tester) async {
    final rig = DetectionRig(tester);
    await rig.openMatch();
    expect(rig.camera.handle.closed, isFalse);
    await rig.tap('inputGrid');
    expect(rig.camera.handle.closed, isTrue);
    await throwOnGrid(tester, 'T20 T20 T20');
    expect(rig.speech.said, ['180. Rest 321.']);
  });
}

/// The SYNTHETIC board that the tests film.
SyntheticBoard get testBoard => _board;

/// The darts of the only stored match, as logged.
List<DartThrown> storedDarts(MemoryMatchRepository repo) => [
  for (final e in StoredMatch.fromJson(repo.files.values.single).match.events)
    if (e is DartThrown) e,
];
