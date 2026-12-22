import 'dart:io';
import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';
import 'package:image/image.dart' as img;
import 'package:test/test.dart';

import '../recording/recording_test.dart' show meta;

/// SYNTHETIC session: every capture is a picture before and after.
void main() {
  final board = SyntheticBoard(SyntheticCamera.placed());
  final crop = CropRect.aroundBoard(board.calibration)
      .union(BoardView(board.calibration).crop);
  final t20 = SyntheticDart(BoardPoint.polar(103, 0));
  final s6 = SyntheticDart(BoardPoint.polar(140, 92), tiltDegrees: 6);
  final d3 = SyntheticDart(BoardPoint.polar(166, 180), tiltDegrees: 4);

  Uint8List jpeg(List<SyntheticDart> darts) {
    final f = board.render(darts: darts);
    final p = img.Image(width: crop.width, height: crop.height);
    for (final q in p) {
      final v = f.pixel(crop.x + q.x, crop.y + q.y);
      q.setRgb(v, v, v);
    }
    return img.encodeJpg(p, quality: 90);
  }

  LabeledDart truth(SyntheticDart d) =>
      LabeledDart(field: d.field, tip: board.tipOf(d));

  Capture capture(int id, CaptureLabel? label) => Capture(
    id: id,
    timestamp: DateTime.utc(2026, 12, 22),
    trigger: CaptureTrigger.motion,
    crop: crop,
    label: label,
  );

  final pictures = <String, Uint8List>{};
  void store(Capture c, List<SyntheticDart> a, List<SyntheticDart> b) {
    pictures[c.frameBefore] = jpeg(a);
    pictures[c.frameAfter] = jpeg(b);
  }

  late final RecordingSession session = () {
    final captures = [
      capture(1, CaptureLabel(darts: [truth(t20)])),
      // Two darts at once; labelled in any order.
      capture(2, CaptureLabel(darts: [truth(d3), truth(s6)])),
      capture(3, const CaptureLabel(removal: true)),
      // Nothing new, a bounce-out and one that was not labelled.
      capture(4, const CaptureLabel()),
      capture(
        5,
        const CaptureLabel(darts: [LabeledDart(field: DartField.miss)]),
      ),
      capture(6, null),
      // Labelled, but not visible in the pictures.
      capture(7, CaptureLabel(darts: [truth(s6)])),
    ];
    store(captures[0], [], [t20]);
    store(captures[1], [t20], [t20, s6, d3]);
    for (final c in captures.skip(2)) {
      store(c, [], []);
    }
    return RecordingSession(meta(board.calibration), captures);
  }();

  test('runs the detection again and compares it with the labels', () {
    final r = replaySession(session, (n) => pictures[n]!);
    expect(r.report.count, 3);
    expect(r.report.fieldCorrect, 3);
    expect(r.report.meanErrorMm, lessThan(2));
    expect(r.report.missed, 1);
    expect(r.report.fieldAccuracyOfAll, 0.75);
    expect(r.falseAlarms, 0);
    expect(r.falseAlarmCaptures, 2);
    expect(r.millis, greaterThan(0));
    expect(r.samples.map((s) => s.source), hasLength(3));
    final second = r.session.captures[1];
    expect(second.predictions.map((p) => p.field), [d3.field, s6.field]);
    expect(second.predictions.first.latencyMs, isNull);
    expect(r.summary(), contains('3 von 4 Darts'));
    expect(r.summary(), contains('missed_darts,1'));
    expect(r.summary(), contains('field_accuracy_of_all,0.7500'));
  });

  test('darts nobody labelled are false alarms', () {
    final r = replaySession(
      RecordingSession(session.meta, [
        session.captures[0].withLabel(const CaptureLabel()),
        session.captures[1].withLabel(CaptureLabel(darts: [truth(s6)])),
      ]),
      (n) => pictures[n]!,
    );
    expect(r.falseAlarms, 2);
    expect(r.report.fieldCorrect, 1);
  });

  test('is part of the evaluation of an export', () async {
    final dir = Directory.systemTemp.createTempSync('replay');
    addTearDown(() => dir.deleteSync(recursive: true));
    for (final MapEntry(:key, :value) in pictures.entries) {
      File('${dir.path}/$key')
        ..createSync(recursive: true)
        ..writeAsBytesSync(value);
    }
    final zip = File('${dir.path}/export.zip');
    await writeExportZip(session, dir, zip);
    final text = await evaluatePath(zip.path, StringBuffer());
    expect(text, contains('Keine Vorhersagen vom Handy'));
    expect(text, contains('3 von 4 Darts'));
  });

  test('a picture of the wrong size is refused', () {
    expect(
      () => replaySession(
        session,
        (_) => img.encodeJpg(img.Image(width: 8, height: 8)),
      ),
      throwsFormatException,
    );
  });
}
