import 'dart:io';
import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

import '../recording/recording_test.dart' show meta, syntheticCalibration;

/// SYNTHETIC sequence: still, a bright block appears (a "dart"), still.
List<GrayFrame> throwSequence() => [
  for (var i = 0; i < 40; i++)
    GrayFrame(
      width: 64,
      height: 36,
      bytes: Uint8List(64 * 36)
        ..fillRange(0, 64 * 36, 90)
        ..fillRange(10 * 64, i >= 10 ? 14 * 64 : 10 * 64, 220),
      timestampMicros: i * 33333,
    ),
];

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('eval'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('a sequence folder gives CSV and one settled throw', () async {
    final w = SequenceWriter(Directory('${dir.path}/seq'));
    for (final f in throwSequence()) {
      await w.add(f);
    }
    await w.close();
    final out = StringBuffer();
    final summary = await evaluatePath('${dir.path}/seq', out);
    final lines = out.toString().trim().split('\n');
    expect(lines.first, SequenceEvaluator.header);
    expect(lines, hasLength(41));
    expect(lines.where((l) => l.contains(',settled,')), hasLength(1));
    expect(summary, contains('40 Bilder'));
    expect(summary, contains('1 Würfe/Ruhephasen'));
    expect(
      () => evaluatePath('${dir.path}/nothing', StringBuffer()),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('an export ZIP is read with its settings and labels', () async {
    final session = RecordingSession(meta(syntheticCalibration()), [
      Capture(
        id: 1,
        timestamp: DateTime.utc(2026, 12, 21),
        trigger: CaptureTrigger.motion,
        crop: const CropRect.full(1280, 720),
        sequence: 'sequences/000001',
        label: CaptureLabel(
          darts: [
            LabeledDart(
              field: DartField.parse('T20'),
              tip: const ImagePoint(640, 300),
            ),
          ],
        ),
      ),
    ]);
    final seq = Directory('${dir.path}/s/sequences/000001')
      ..createSync(recursive: true);
    for (final MapEntry(:key, :value) in sequenceFiles(
      throwSequence(),
    ).entries) {
      File('${seq.path}/$key').writeAsBytesSync(value);
    }
    final zip = File('${dir.path}/export.zip');
    await writeExportZip(session, Directory('${dir.path}/s'), zip);

    final out = StringBuffer();
    final summary = await evaluatePath(zip.path, out);
    expect(out.toString(), contains('000001,10,'));
    expect(summary, contains('1 Aufnahmen, 1 gelabelt, 1 Darts'));
    expect(summary, contains('Keine Vorhersagen'));
    expect(summary, contains('1 gelabelte Aufnahmen ohne Bilder'));

    // With predictions the report is printed.
    final withPrediction = RecordingSession(session.meta, [
      Capture(
        id: 1,
        timestamp: DateTime.utc(2026, 12, 21),
        trigger: CaptureTrigger.motion,
        crop: const CropRect.full(1280, 720),
        predictions: [
          Prediction(method: 'classic', field: DartField.parse('S20')),
        ],
        label: session.captures.single.label,
      ),
    ]);
    await writeExportZip(withPrediction, Directory('${dir.path}/s'), zip);
    final summary2 = await evaluatePath(
      zip.path,
      StringBuffer(),
      config: const VisionConfig(settleMicros: 100000),
    );
    expect(summary2, contains('field_accuracy,0.0000'));
    expect(summary2, contains('segment_accuracy,1.0000'));
  });
}
