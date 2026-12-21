// Writes a small SYNTHETIC export ZIP (like the app's recording mode) for
// the Python tests in ml/tests: a board seen straight from the front in
// 320 × 180 gray frames, the tips drawn as white dots. No real photos.
//
// Usage (from packages/core):
//   dart run tool/make_export_fixture.dart [../../ml/tests/fixtures/synthetic_export.zip]
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';

/// Board centre (160, 90), 0.45 px per mm.
ImagePoint toFrame(BoardPoint p) =>
    ImagePoint(160 + 0.45 * p.x, 90 - 0.45 * p.y);

/// A gray frame with a white 3 × 3 dot at every tip in [tips].
YuvFrame frameWith(List<ImagePoint> tips) {
  final bytes = Uint8List(320 * 180)..fillRange(0, 320 * 180, 90);
  for (final t in tips) {
    for (var y = t.y.round() - 1; y <= t.y.round() + 1; y++) {
      for (var x = t.x.round() - 1; x <= t.x.round() + 1; x++) {
        bytes[y * 320 + x] = 255;
      }
    }
  }
  return YuvFrame(y: GrayFrame(width: 320, height: 180, bytes: bytes));
}

Future<void> main(List<String> args) async {
  final out = File(
    args.isEmpty ? '../../ml/tests/fixtures/synthetic_export.zip' : args.first,
  );
  final calibration = Calibration.compute(
    [
      for (final p in CalibrationTargets.rimPoints()) toFrame(p),
      toFrame(CalibrationTargets.bull),
    ],
    imageWidth: 320,
    imageHeight: 180,
    now: DateTime.utc(2026, 12, 21, 18),
  ).calibration!;
  final crop = CropRect.aroundBoard(calibration);
  final t20 = toFrame(BoardPoint.polar(103, 0));
  final s3 = toFrame(BoardPoint.polar(130, 180));

  // (label, tips visible after the capture)
  final steps = <(CaptureLabel?, List<ImagePoint>)>[
    (
      CaptureLabel(
        darts: [LabeledDart(field: const TripleField(20), tip: t20)],
      ),
      [t20],
    ),
    (
      CaptureLabel(
        darts: [
          LabeledDart(field: const SingleField(3), tip: s3),
          const LabeledDart(field: DartField.miss),
        ],
      ),
      [t20, s3],
    ),
    (const CaptureLabel(removal: true), []),
    (null, [s3]), // not labelled yet
    (const CaptureLabel(), [s3]), // nothing new
    (const CaptureLabel(removal: true), []),
  ];

  final dir = Directory.systemTemp.createTempSync('fixture_');
  final captures = <Capture>[];
  var before = frameWith([]);
  for (final (i, (label, tips)) in steps.indexed) {
    final id = i + 1;
    final after = frameWith(tips);
    final capture = Capture(
      id: id,
      timestamp: DateTime.utc(2026, 12, 21, 18, 0, id),
      trigger: CaptureTrigger.motion,
      crop: crop,
      sequence: id == 1 ? 'sequences/000001' : null,
      motionMillis: 350,
      label: label,
    );
    for (final (path, frame) in [
      (capture.frameBefore, before),
      (capture.frameAfter, after),
    ]) {
      File('${dir.path}/$path')
        ..createSync(recursive: true)
        ..writeAsBytesSync(frame.encodeJpeg(crop, quality: 80));
    }
    if (id == 1) {
      final files = sequenceFiles([
        for (var k = 0; k < 4; k++)
          GrayFrame(
            width: 80,
            height: 45,
            bytes: Uint8List(80 * 45)..fillRange(0, 80 * 45, 90 + k),
            timestampMicros: k * 33333,
          ),
      ]);
      for (final MapEntry(:key, :value) in files.entries) {
        File('${dir.path}/sequences/000001/$key')
          ..createSync(recursive: true)
          ..writeAsBytesSync(value);
      }
    }
    captures.add(capture);
    before = after;
  }
  final session = RecordingSession(
    SessionMeta(
      sessionId: 's-2026-12-21-01',
      createdAt: DateTime.utc(2026, 12, 21, 18),
      appVersion: 'synthetic',
      deviceModel: 'synthetic',
      imageWidth: 320,
      imageHeight: 180,
      displayQuarterTurns: 1,
      calibration: calibration,
      visionConfig: const VisionConfig(),
    ),
    captures,
  );
  out.parent.createSync(recursive: true);
  await writeExportZip(session, dir, out);
  dir.deleteSync(recursive: true);
  stdout.writeln('${out.path}: ${out.lengthSync()} Bytes');
}
