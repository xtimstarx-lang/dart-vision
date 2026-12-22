import 'dart:convert';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';
import 'package:dartvision_app/app_info.dart';
import 'package:dartvision_app/data/match_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../fake_camera.dart';
import '../helpers.dart';
import 'calibration_test.dart' show boardToFrame, bull, rim;
import 'camera_test.dart' show scrollTo, settle;

/// The SYNTHETIC calibration of the fake 320 × 180 frames.
Calibration testCalibration() => Calibration.compute(
  [...rim, bull],
  imageWidth: 320,
  imageHeight: 180,
  now: DateTime.utc(2026, 12, 21, 18),
).calibration!;

/// Frame pixel of a board point given as radius (mm) and angle (degrees
/// clockwise from 20).
ImagePoint at(double r, double angle) =>
    boardToFrame(BoardPoint.polar(r, angle));

/// A stored session of the fake camera with [captures].
RecordingSession fixtureSession(
  List<Capture> captures, {
  String id = 's-2026-12-21-01',
}) => RecordingSession(
  SessionMeta(
    sessionId: id,
    createdAt: DateTime.utc(2026, 12, 21, 18),
    appVersion: '0.5.0',
    deviceModel: 'Testgerät',
    imageWidth: 320,
    imageHeight: 180,
    displayQuarterTurns: 1,
    calibration: testCalibration(),
    visionConfig: const VisionConfig(),
  ),
  captures,
);

Capture fixtureCapture(int id, {CaptureLabel? label, List<Prediction>? p}) =>
    Capture(
      id: id,
      timestamp: DateTime.utc(2026, 12, 21, 18, 0, id),
      trigger: CaptureTrigger.motion,
      crop: CropRect.aroundBoard(testCalibration()),
      motionMillis: 300,
      predictions: p ?? const [],
      label: label,
    );

class RecRig {
  RecRig(this.tester, {Calibration? calibration})
    : calibration = calibration ?? testCalibration();

  final WidgetTester tester;
  final Calibration calibration;
  final camera = FakeCameraService();
  late final calibrations = MemoryCalibrationStore(calibration.toJson());
  final recordings = MemoryRecordingStore();
  final share = FakeShareService();
  final matches = MemoryMatchRepository();
  int _t = 0;

  /// The part of the frame that the label screen shows.
  CropRect crop = CropRect.aroundBoard(testCalibration());

  Future<void> openApp() async {
    usePhoneSize(tester);
    await tester.pumpWidget(
      testApp(
        matches,
        camera: camera,
        calibrations: calibrations,
        recordings: recordings,
        share: share,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> frames(int n, {bool moving = false}) async {
    _t = camera.handle.emitFrames(n, startMicros: _t, moving: moving);
    await settle(tester);
  }

  /// Home → setup assistant with the last calibration → recording.
  Future<void> openRecording({Future<void> Function()? film}) async {
    film ??= () => frames(5);
    await openApp();
    await tester.tap(find.byKey(const Key('homeCamera')));
    await settle(tester);
    await film();
    await scrollTo(tester, find.byKey(const Key('useLastCalibration')));
    await tester.tap(find.byKey(const Key('useLastCalibration')));
    await settle(tester);
    await scrollTo(tester, find.byKey(const Key('toRecording')));
    await tester.tap(find.byKey(const Key('toRecording')));
    await settle(tester);
    await film();
  }

  /// Home → recordings → the session tile.
  Future<void> openSession(String id) async {
    await openApp();
    await tapKey(tester, 'homeRecordings');
    await tester.tap(find.byKey(Key('session_$id')));
    await tester.pumpAndSettle();
  }

  /// Screen position of a frame pixel on the label picture (the crop is
  /// turned a quarter turn clockwise, like the camera picture).
  Offset onLabel(ImagePoint p) {
    final c = crop;
    final picture = find.byKey(const Key('labelImage'));
    final topLeft = tester.getTopLeft(picture);
    final size = tester.getSize(picture);
    final r = DisplayRotation(1, c.width, c.height);
    final d = r.toDisplay(ImagePoint(p.x - c.x, p.y - c.y));
    return topLeft +
        Offset(
          d.x * size.width / r.displayWidth,
          d.y * size.height / r.displayHeight,
        );
  }

  Future<void> tapLabel(ImagePoint p) async {
    await tester.tapAt(onLabel(p));
    await tester.pump();
  }
}

void main() {
  testWidgets('recording, labelling and exporting a session', (tester) async {
    final rig = RecRig(tester);
    await rig.openRecording();
    expect(find.text('Würfe aufnehmen'), findsWidgets);
    rig.camera.handle.chroma = true;

    await scrollTo(tester, find.byKey(const Key('recordingKeepSequence')));
    await tester.tap(find.byKey(const Key('recordingKeepSequence')));
    await settle(tester);
    await tapKey(tester, 'recordingStart');
    await rig.frames(1);
    expect(find.text('Bereit für den nächsten Wurf'), findsOneWidget);
    expect(textOf(tester, 'recordingCount'), 'Noch keine Aufnahme');

    // A throw: motion, then the board is still again; the after picture
    // is the next frame.
    await rig.frames(6, moving: true);
    expect(find.text('Bewegung erkannt …'), findsOneWidget);
    await rig.frames(20);
    await rig.frames(1);
    expect(textOf(tester, 'recordingCount'), '1 Aufnahme');
    expect(textOf(tester, 'recordingLast'), 'Zuletzt gespeichert: Nr. 1');

    await tapKey(tester, 'recordingCaptureNow');
    await rig.frames(1);
    expect(textOf(tester, 'recordingCount'), '2 Aufnahmen');

    final id = rig.recordings.sessions.keys.single;
    expect(id, matches(RegExp(r'^s-\d{4}-\d{2}-\d{2}-01$')));
    final files = rig.recordings.files[id]!;
    expect(
      files.keys,
      containsAll([
        'frames/000001_before.jpg',
        'frames/000001_after.jpg',
        'frames/000002_before.jpg',
        'frames/000002_after.jpg',
        'sequences/000001/sequence.json',
      ]),
    );
    final stored = (await rig.recordings.load(id))!;
    // The picture shows the board and the space in front of it, where the
    // darts reach.
    final crop = rig.crop = stored.captures.first.crop;
    expect(crop.union(CropRect.aroundBoard(testCalibration())), crop);
    final jpeg = img.decodeJpg(files['frames/000001_after.jpg']!)!;
    expect((jpeg.width, jpeg.height), (crop.width, crop.height));
    // The colour planes made it into the picture: U above, V below 128
    // tint the gray towards blue.
    final px = jpeg.getPixel(10, 10);
    expect(px.b, greaterThan(px.r + 20));

    expect(stored.meta.deviceModel, 'Testgerät');
    expect(stored.meta.appVersion, appVersion);
    expect(stored.meta.displayQuarterTurns, 1);
    expect(stored.meta.imageWidth, 320);
    expect(stored.captures.map((c) => c.trigger), [
      CaptureTrigger.motion,
      CaptureTrigger.manual,
    ]);
    expect(stored.captures.first.motionMillis, greaterThan(0));
    expect(stored.captures.first.sequence, 'sequences/000001');
    final sequence = framesFromSequenceFiles({
      for (final MapEntry(:key, :value) in files.entries)
        if (key.startsWith('sequences/000001/'))
          key.substring('sequences/000001/'.length): value,
    });
    expect(sequence, isNotEmpty);

    // Finishing leads to the session.
    await tapKey(tester, 'recordingFinish');
    await settle(tester);
    expect(textOf(tester, 'sessionSummary'), '2 Aufnahmen, 0 gelabelt');
    expect(find.text('noch nicht gelabelt · per Knopf'), findsOneWidget);

    // Label capture 1: T20 and D3, D3 dragged to S3, T20 corrected to S20.
    await tapKey(tester, 'sessionLabel');
    expect(find.text('Nr. 1 labeln'), findsOneWidget);
    await rig.tapLabel(at(103, 0));
    expect(find.text('1: T20'), findsOneWidget);
    await rig.tapLabel(at(166, 180));
    expect(find.text('2: D3'), findsOneWidget);

    final gesture = await tester.startGesture(rig.onLabel(at(166, 180)));
    await gesture.moveBy(const Offset(0, 4));
    await tester.pump();
    await gesture.moveTo(rig.onLabel(at(130, 180)));
    await tester.pump();
    expect(find.byKey(const Key('labelMagnifier')), findsOneWidget);
    await gesture.up();
    await tester.pump();
    expect(find.byKey(const Key('labelMagnifier')), findsNothing);
    expect(find.text('2: S3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('labelDart0')));
    await tester.pumpAndSettle();
    expect(find.text('Feld für Pfeil 1'), findsWidgets);
    await throwOnGrid(tester, 'S20', within: find.byType(BottomSheet));
    expect(find.text('1: S20 (korrigiert)'), findsOneWidget);

    // Before / after toggle.
    await tester.tap(find.text('Vorher'));
    await tester.pump();
    await tester.tap(find.text('Nachher'));
    await tester.pump();

    await tester.tap(find.byKey(const Key('labelSave')));
    await tester.pumpAndSettle();
    expect(find.text('Nr. 2 labeln'), findsOneWidget);
    await tester.tap(find.byKey(const Key('labelNothing')));
    await tester.pumpAndSettle();
    expect(textOf(tester, 'sessionSummary'), '2 Aufnahmen, 2 gelabelt');
    expect(find.text('S20, S3'), findsOneWidget);

    final labelled = (await rig.recordings.load(id))!;
    final darts = labelled.captures.first.label!.darts;
    expect(darts.map((d) => d.field.label), ['S20', 'S3']);
    expect(darts.map((d) => d.fieldCorrected), [true, false]);
    final tip = labelled.meta.calibration.imageToBoard.toBoard(darts[1].tip!)!;
    expect(tip.distanceTo(BoardPoint.polar(130, 180)), lessThan(3));
    expect(labelled.captures.last.label!.isEmpty, isTrue);
    expect(labelled.throwLines(), hasLength(2));

    // Export: cancel first, then confirm the privacy hint.
    await tester.tap(find.byKey(const Key('sessionExport')));
    await tester.pumpAndSettle();
    expect(find.textContaining('den Raum oder Personen'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(rig.share.calls, isEmpty);

    await tester.tap(find.byKey(const Key('sessionExport')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exportConfirm')));
    await tester.pumpAndSettle();
    final (exported, fileName) = rig.recordings.exports.single;
    expect(exported, id);
    expect(
      fileName,
      matches(RegExp(r'^dartvision_export_\d{4}-\d{2}-\d{2}_\d{6}\.zip$')),
    );
    expect(rig.share.calls.single.$1, ['/share/$fileName']);
    expect(rig.share.calls.single.$2, 'DartVision-Aufnahmen $id');

    // Deleting removes the session and goes back.
    await tester.tap(find.byKey(const Key('sessionDelete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sessionDeleteConfirm')));
    await settle(tester);
    expect(rig.recordings.sessions, isEmpty);
    expect(rig.recordings.files, isEmpty);
    expect(find.text('Kamera einrichten'), findsOneWidget);
  });

  testWidgets('a recorded throw knows what the detection says', (tester) async {
    // SYNTHETIC pictures of a board with real size.
    final play = SyntheticPlay(SyntheticBoard(SyntheticCamera.placed()));
    final rig = RecRig(tester, calibration: play.board.calibration);
    Future<void> film(Iterable<GrayFrame> frames) async {
      frames.forEach(rig.camera.handle.emit);
      await settle(tester);
    }

    await rig.openRecording(film: () => film(play.quiet(0.3)));
    await tapKey(tester, 'recordingStart');
    await film(play.quiet(0.5));
    await film([
      ...play.throwDart(SyntheticDart(BoardPoint.polar(103, 1))),
      ...play.quiet(0.8),
    ]);
    await film(play.quiet(0.2));
    expect(textOf(tester, 'recordingCount'), '1 Aufnahme');

    final id = rig.recordings.sessions.keys.single;
    final stored = (await rig.recordings.load(id))!;
    expect(stored.meta.hFovDegrees, const VisionConfig().hFovDegrees);
    final p = stored.captures.single.predictions.single;
    expect(p.field.label, 'T20');
    expect(p.method, 'classic');
    // Waiting for the still picture is part of the time.
    expect(p.latencyMs, greaterThan(300));
  });

  testWidgets('recording needs a calibration and leads to the setup', (
    tester,
  ) async {
    final rig = RecRig(tester)..calibrations.json = null;
    await rig.openApp();
    await tapKey(tester, 'homeRecordings');
    expect(find.byKey(const Key('sessionsEmpty')), findsOneWidget);

    await tester.tap(find.byKey(const Key('sessionsNew')));
    await settle(tester);
    expect(
      find.text('Zum Aufnehmen muss die Scheibe kalibriert sein.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('recordingToSetup')));
    await settle(tester);
    expect(find.text('Kamera einrichten'), findsOneWidget);
    await scrollTo(tester, find.byKey(const Key('toCalibration')));
    expect(find.byKey(const Key('toRecording')), findsNothing);
  });

  testWidgets('leaving the recording screen ends the session', (tester) async {
    final rig = RecRig(tester);
    await rig.openRecording();
    await tapKey(tester, 'recordingStart');
    await rig.frames(1);
    await tapKey(tester, 'recordingCaptureNow');
    await rig.frames(1);
    expect(textOf(tester, 'recordingCount'), '1 Aufnahme');

    await tester.tap(find.byTooltip('Zurück'));
    await settle(tester);
    expect(find.text('Kamera einrichten'), findsOneWidget);
    final session = (await rig.recordings.list()).single;
    expect(session.captures, hasLength(1));
    // Gray frames without colour planes still give pictures.
    final jpeg = img.decodeJpg(
      rig.recordings.files[session.meta.sessionId]!['frames/000001_after.jpg']!,
    )!;
    final px = jpeg.getPixel(10, 10);
    expect(px.r, closeTo(90, 3));
    expect(px.b, closeTo(px.r, 3));
    // No sequence unless asked for.
    expect(session.captures.single.sequence, isNull);
  });

  testWidgets('labelling misses, undo, removal and the three-dart limit', (
    tester,
  ) async {
    final rig = RecRig(tester);
    await rig.recordings.save(
      fixtureSession([fixtureCapture(1), fixtureCapture(2)]),
    );
    await rig.openSession('s-2026-12-21-01');
    expect(textOf(tester, 'sessionSummary'), '2 Aufnahmen, 0 gelabelt');

    await tester.tap(find.byKey(const Key('capture_2')));
    await tester.pumpAndSettle();
    expect(find.text('Nr. 2 labeln'), findsOneWidget);
    expect(
      tester
          .widget<ButtonStyleButton>(find.byKey(const Key('labelSave')))
          .onPressed,
      isNull,
    );
    await rig.tapLabel(at(50, 90)); // S6
    await rig.tapLabel(at(5, 0)); // Bull
    await rig.tapLabel(at(130, 270)); // S11
    expect(
      find.text(
        'Drei Pfeile markiert. Mit „Letzten löschen“ entfernst '
        'du einen.',
      ),
      findsOneWidget,
    );
    await rig.tapLabel(at(130, 0)); // ignored, three darts already
    expect(find.byKey(const Key('labelDart3')), findsNothing);
    // Tapping an existing tip selects it instead of adding one.
    await rig.tapLabel(at(5, 0));
    expect(find.byKey(const Key('labelDart3')), findsNothing);

    await tester.tap(find.byKey(const Key('labelUndo')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('labelMiss')));
    await tester.pump();
    expect(find.text('3: Miss'), findsOneWidget);
    await tester.tap(find.byKey(const Key('labelSave')));
    await tester.pumpAndSettle();

    // Capture 1 is the remaining open one.
    expect(find.text('Nr. 1 labeln'), findsOneWidget);
    await tester.tap(find.byKey(const Key('labelRemoval')));
    await tester.pumpAndSettle();
    expect(textOf(tester, 'sessionSummary'), '2 Aufnahmen, 2 gelabelt');
    expect(find.text('Pfeile gezogen'), findsOneWidget);
    expect(find.text('S6, Bull, Miss'), findsOneWidget);

    final s = (await rig.recordings.load('s-2026-12-21-01'))!;
    expect(s.byId(1)!.label!.removal, isTrue);
    expect(s.byId(2)!.label!.darts.last.tip, isNull);

    // Labelling again starts from the stored label.
    await tester.tap(find.byKey(const Key('sessionLabel')));
    await tester.pumpAndSettle();
    expect(find.text('Nr. 1 labeln'), findsOneWidget);
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('capture_2')));
    await tester.pumpAndSettle();
    expect(find.text('2: Bull'), findsOneWidget);

    // The sessions list shows the counts.
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    expect(find.text('2 Aufnahmen, 2 gelabelt'), findsOneWidget);
  });

  testWidgets('evaluation without predictions explains what comes', (
    tester,
  ) async {
    final rig = RecRig(tester);
    await rig.recordings.save(
      fixtureSession([
        fixtureCapture(1, label: const CaptureLabel(removal: true)),
        fixtureCapture(2),
      ]),
    );
    await rig.openApp();
    await tapKey(tester, 'homeRecordings');
    await tester.tap(find.byKey(const Key('sessionsEvaluation')));
    await tester.pumpAndSettle();
    expect(textOf(tester, 'evaluationLabeled'), 'Gelabelte Aufnahmen: 1 von 2');
    expect(find.byKey(const Key('evaluationEmpty')), findsOneWidget);
    expect(find.byKey(const Key('evaluationShare')), findsNothing);
  });

  testWidgets('evaluation figures from labels and matches, shared as CSV', (
    tester,
  ) async {
    final rig = RecRig(tester);
    final t20 = at(103, 0);
    await rig.recordings.save(
      fixtureSession([
        fixtureCapture(
          1,
          label: CaptureLabel(
            darts: [
              LabeledDart(field: const TripleField(20), tip: t20),
              LabeledDart(field: const SingleField(1), tip: at(130, 18)),
            ],
          ),
          p: [
            Prediction(
              method: 'classic',
              field: const TripleField(20),
              tip: ImagePoint(t20.x + 0.45, t20.y),
              latencyMs: 300,
            ),
            const Prediction(
              method: 'classic',
              field: SingleField(20),
              latencyMs: 500,
            ),
          ],
        ),
      ]),
    );
    final match = StoredMatch.start(
      X01Settings(players: ['Spieler']),
      now: DateTime(2026, 12, 21, 19),
    );
    await rig.matches.save(
      match.withMatch(
        match.match.throwDart(
          const DartThrown(
            SingleField(1),
            source: DartSource.classic,
            prediction: Prediction(
              method: 'classic',
              field: SingleField(20),
              latencyMs: 400,
            ),
          ),
        ),
      ),
    );

    await rig.openApp();
    await tapKey(tester, 'homeRecordings');
    await tester.tap(find.byKey(const Key('sessionsEvaluation')));
    await tester.pumpAndSettle();

    expect(textOf(tester, 'evaluationDarts'), 'Verglichene Darts: 3');
    String figure(String key) => tester
        .widget<Text>(
          find
              .descendant(of: find.byKey(Key(key)), matching: find.byType(Text))
              .last,
        )
        .data!;
    expect(figure('evaluationField'), '33,3 %');
    expect(figure('evaluationSegment'), '33,3 %');
    expect(figure('evaluationRing'), '100,0 %');
    expect(find.text('1,0 mm (bei 1 Dart)'), findsOneWidget);
    expect(find.text('Mittel 400 ms, 95 % unter 500 ms'), findsOneWidget);
    expect(find.text('S20 statt S1: 2×'), findsOneWidget);

    await scrollTo(tester, find.byKey(const Key('evaluationShare')));
    await tester.tap(find.byKey(const Key('evaluationShare')));
    await tester.pumpAndSettle();
    final paths = rig.share.calls.single.$1;
    expect(paths, hasLength(2));
    final summary = rig.recordings.shared.entries
        .firstWhere((e) => e.key.startsWith('dartvision_auswertung_'))
        .value;
    expect(utf8.decode(summary), contains('darts,3\n'));
    final perDart = rig.recordings.shared.entries
        .firstWhere((e) => e.key.startsWith('dartvision_darts_'))
        .value;
    expect(utf8.decode(perDart).trim().split('\n'), hasLength(4));
  });
}
