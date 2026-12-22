import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';
import 'package:test/test.dart';

/// All pictures in this file are SYNTHETIC.
void main() {
  final board = SyntheticBoard(SyntheticCamera.placed(), noiseSigma: 3);
  final detector = ClassicDetector(BoardView(board.calibration));

  GrayFrame still({
    List<SyntheticDart> darts = const [],
    SyntheticLamp? lamp,
    SyntheticHand? hand,
    double gain = 1,
    double offset = 0,
    (double, double) shift = (0, 0),
  }) => GrayFrame.mean([
    for (var i = 0; i < 4; i++)
      detector.view.cropOf(
        board.render(
          darts: darts,
          lamp: lamp,
          hand: hand,
          gain: gain,
          offset: offset,
          shift: shift,
        ),
      ),
  ]);

  /// The single dart found when [dart] lands beside [old].
  DetectedDart find(
    SyntheticDart dart, {
    List<SyntheticDart> old = const [],
    SyntheticLamp? lamp,
    double gain = 1,
    double offset = 0,
    (double, double) shift = (0, 0),
  }) {
    final a = detector.analyze(
      still(darts: old, lamp: lamp),
      still(
        darts: [...old, dart],
        lamp: lamp,
        gain: gain,
        offset: offset,
        shift: shift,
      ),
    );
    expect(a.kind, ChangeKind.darts);
    return a.darts.single;
  }

  final t20 = SyntheticDart(BoardPoint.polar(103, 0));
  final s6 = SyntheticDart(
    BoardPoint.polar(140, 92),
    tiltDegrees: 8,
    tiltTowards: 300,
  );

  group('one dart', () {
    for (final (name, style) in [
      ('bright', DartStyle.bright),
      ('dark', DartStyle.dark),
      ('medium', DartStyle.medium),
    ]) {
      test('$name dart: tip below 2 mm off, right field', () {
        // One dart in the middle of each kind of single field and ring.
        for (final (r, a) in [
          (60.0, 18.0),
          (140.0, 72.0),
          (103.0, 162.0),
          (130.0, 306.0),
          (0.0, 0.0),
        ]) {
          final d = SyntheticDart(BoardPoint.polar(r, a), style: style);
          final f = find(d);
          // The point of the dark dart is as bright as the red rings: there
          // the detection can only guess how far it reaches.
          final guess =
              style == DartStyle.dark && ringOf(d.field) != Ring.single;
          expect(
            f.point.distanceTo(d.tip),
            lessThan(guess ? 4 : 2),
            reason: '$r mm $a°',
          );
          if (guess) expect(f.doubts, contains(DartDoubt.hiddenTip));
          expect(f.field, d.field, reason: '$r mm $a°');
        }
      });
    }

    test('describes the dart', () {
      final f = find(t20);
      expect(f.tip.distanceTo(board.tipOf(t20)), lessThan(1.5));
      expect(f.field, DartField.tripleOf(20));
      expect(f.tiltDegrees, lessThan(5));
      expect(f.lengthMm, inInclusiveRange(110, 175));
      expect(f.elongation, greaterThan(2.5));
      expect(f.support, greaterThan(0.8));
      expect(f.confidence, greaterThan(0.6));
      expect(f.shadowAngleDegrees, isNull);
      expect(f.area.length, greaterThan(300));
      expect('$f', contains('T20'));
      final p = f.toPrediction();
      expect(p.method, 'classic');
      expect(p.field, f.field);
      expect(p.tip, f.tip);
    });

    test('near a wire the result is marked as uncertain', () {
      final f = find(SyntheticDart(BoardPoint.polar(130, 9.3)));
      expect(f.doubts, contains(DartDoubt.nearWire));
      expect(f.confidence, lessThan(0.8));
    });

    test('leaning darts, other darts in the board, other light', () {
      for (final (gain, offset) in [(1.0, 0.0), (0.85, 8.0), (1.1, -5.0)]) {
        final f = find(s6, old: [t20], gain: gain, offset: offset);
        expect(f.point.distanceTo(s6.tip), lessThan(2));
        expect(f.field, DartField.singleOf(6));
      }
    });

    test('a vibration of the phone by half a pixel does not matter', () {
      final f = find(s6, shift: (0.4, -0.3));
      expect(f.point.distanceTo(s6.tip), lessThan(2));
    });
  });

  group('shadow', () {
    for (final (name, lamp) in const [
      ('lamp above', SyntheticLamp()),
      ('lamp beside', SyntheticLamp(slopeX: -0.5, slopeY: 0)),
      ('shadow opposite', SyntheticLamp(slopeX: 0, slopeY: -0.6)),
    ]) {
      test('$name: the shadow is not taken for the dart', () {
        for (final d in [t20, s6]) {
          final f = find(d, lamp: lamp);
          expect(f.point.distanceTo(d.tip), lessThan(3));
          expect(f.field, d.field);
        }
      });
    }

    test('the angle between dart and shadow is reported', () {
      final f = find(s6, lamp: const SyntheticLamp(slopeX: -0.5, slopeY: 0));
      expect(f.shadowAngleDegrees, inInclusiveRange(5, 90));
    });
  });

  test('two darts at once', () {
    final a = detector.analyze(still(), still(darts: [t20, s6]));
    expect(a.kind, ChangeKind.darts);
    expect(a.darts.map((d) => d.field).toSet(), {t20.field, s6.field});
    expect(a.differenceMicros + a.searchMicros, greaterThan(0));
    // Only as many as asked for.
    final one = detector.analyze(still(), still(darts: [t20, s6]), maxDarts: 1);
    expect(one.darts, hasLength(1));
  });

  test('nothing new, a hand, something that is no dart', () {
    ChangeKind kind(GrayFrame a, GrayFrame b) => detector.analyze(a, b).kind;
    expect(kind(still(), still()), ChangeKind.none);
    expect(
      kind(still(darts: [t20]), still(darts: [t20], gain: 0.9)),
      ChangeKind.none,
    );
    expect(
      kind(still(), still(hand: const SyntheticHand(x: 600, y: 380))),
      ChangeKind.large,
    );
    // A small ball in the middle of the board.
    final bull = board.tipOf(const SyntheticDart(BoardPoint.origin));
    expect(
      kind(
        still(),
        still(
          hand: SyntheticHand(x: bull.x, y: bull.y, radiusX: 16, radiusY: 16),
        ),
      ),
      ChangeKind.unclear,
    );
  });

  test('acceptance (spec M6): synthetic tip error below 2 mm', () {
    // Random darts, up to two others in the board, tilt up to 12°, noise.
    // The full table comes from `dart run bin/eval_synthetic.dart`.
    final r = evaluateSynthetic(SyntheticSetup.all.first, throws: 25);
    expect(r.report.missed, 0);
    expect(r.errorQuantile(0.5), lessThan(0.6));
    expect(r.errorQuantile(0.9), lessThan(2));
    expect(r.report.fieldAccuracy, greaterThanOrEqualTo(0.92));
    expect(r.wrongButSure, lessThanOrEqualTo(1));
    expect(r.uncertain, lessThan(10));
    expect(r.extra, lessThanOrEqualTo(1));
    expect(
      r.toCsv().split(',').length,
      // The name of the setup contains commas of its own.
      SyntheticResult.csvHeader.split(',').length +
          ','.allMatches(r.setup.name).length,
    );
    expect(SyntheticSetup.all, hasLength(16));
  });
}
