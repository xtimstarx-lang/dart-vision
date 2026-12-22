import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

import '../recording/recording_test.dart' show meta, syntheticCalibration;

DartField f(String label) => DartField.parse(label);

void main() {
  test('rings and segments', () {
    expect(ringOf(f('T20')), Ring.triple);
    expect(ringOf(f('D5')), Ring.double);
    expect(ringOf(f('S1')), Ring.single);
    expect(ringOf(f('25')), Ring.outerBull);
    expect(ringOf(f('Bull')), Ring.bull);
    expect(ringOf(f('Miss')), Ring.miss);
    expect(sameSegment(f('T20'), f('S20')), isTrue);
    expect(sameSegment(f('T20'), f('T1')), isFalse);
    expect(sameSegment(f('25'), f('Bull')), isTrue);
    expect(sameSegment(f('Miss'), f('Miss')), isTrue);
    expect(sameSegment(f('Miss'), f('Bull')), isFalse);
    expect(sameSegment(f('S20'), f('Bull')), isFalse);
  });

  test('accuracy, confusions, error and latency (SYNTHETIC darts)', () {
    final samples = [
      EvaluationSample(
        predicted: f('T20'),
        actual: f('T20'),
        method: 'classic',
        errorMm: 1,
        latencyMs: 300,
      ),
      EvaluationSample(
        predicted: f('S1'),
        actual: f('T20'),
        method: 'classic',
        errorMm: 9,
        latencyMs: 500,
      ),
      EvaluationSample(
        predicted: f('S1'),
        actual: f('T20'),
        method: 'classic',
        latencyMs: 400,
      ),
      EvaluationSample(
        predicted: f('S20'),
        actual: f('T20'),
        method: 'classic',
      ),
      EvaluationSample(
        predicted: f('T5'),
        actual: f('T20'),
        method: 'classic',
        confidence: 0.4,
        source: 'x#1',
      ),
    ];
    final r = EvaluationReport.of(samples);
    expect(r.count, 5);
    expect(r.fieldCorrect, 1);
    expect(r.segmentCorrect, 2); // T20, S20
    expect(r.ringCorrect, 2); // T20, T5
    expect(r.fieldAccuracy, closeTo(0.2, 1e-12));
    expect(r.segmentAccuracy, closeTo(0.4, 1e-12));
    expect(r.ringAccuracy, closeTo(0.4, 1e-12));
    expect(r.confusions.first.predicted, f('S1'));
    expect(r.confusions.first.actual, f('T20'));
    expect(r.confusions.first.count, 2);
    expect(r.confusions, hasLength(3));
    expect(r.meanErrorMm, 5);
    expect(r.errorSamples, 2);
    expect(r.meanLatencyMs, 400);
    expect(r.p95LatencyMs, 500);

    final summary = r.summaryCsv();
    expect(summary, contains('field_accuracy,0.2000'));
    expect(summary, contains('confusion_S1_as_T20,2'));
    final csv = EvaluationReport.samplesCsv(samples);
    expect(csv.split('\n').first, startsWith('source,method,predicted'));
    expect(csv, contains('x#1,classic,T5,T20,0,0,1,,,0.400'));

    final empty = EvaluationReport.of(const []);
    expect(empty.fieldAccuracy, 0);
    expect(empty.meanErrorMm, isNull);
    expect(empty.p95LatencyMs, isNull);
    expect(empty.summaryCsv(), contains('mean_error_mm,\n'));
  });

  test('samples from labelled captures and from match events', () {
    final c = syntheticCalibration();
    final s = RecordingSession(meta(c), [
      Capture(
        id: 1,
        timestamp: DateTime.utc(2026),
        trigger: CaptureTrigger.motion,
        crop: const CropRect.full(1280, 720),
        predictions: [
          Prediction(
            method: 'classic',
            field: f('S20'),
            tip: const ImagePoint(650, 300),
            latencyMs: 420,
            confidence: 0.7,
          ),
        ],
        label: CaptureLabel(
          darts: [
            LabeledDart(field: f('T20'), tip: const ImagePoint(640, 300)),
          ],
        ),
      ),
      Capture(
        id: 2,
        timestamp: DateTime.utc(2026),
        trigger: CaptureTrigger.motion,
        crop: const CropRect.full(1280, 720),
        predictions: [Prediction(method: 'ml', field: f('D1'))],
      ), // no label: not a sample
    ]);
    final fromSession = samplesFromSession(s);
    expect(fromSession, hasLength(1));
    expect(fromSession.single.source, 's-2026-12-21-01#1');
    expect(fromSession.single.errorMm, greaterThan(0));
    expect(fromSession.single.latencyMs, 420);

    final events = <GameEvent>[
      DartThrown(
        f('T20'),
        source: DartSource.classic,
        prediction: Prediction(
          method: 'classic',
          field: f('T20'),
          latencyMs: 350,
        ),
      ),
      DartThrown(
        f('S1'),
        source: DartSource.classic,
        prediction: Prediction(method: 'classic', field: f('S1')),
      ).corrected(f('S20')),
      DartThrown(f('S5')),
      const TurnEnded(auto: true),
    ];
    final fromMatch = samplesFromEvents(events, source: 'm1');
    expect(fromMatch, hasLength(2));
    expect(fromMatch[1].predicted, f('S1'));
    expect(fromMatch[1].actual, f('S20'));
    expect(fromMatch[1].source, 'm1#1');

    // The prediction survives JSON.
    final back = GameEvent.fromJson(events[1].toJson()) as DartThrown;
    expect(back.prediction!.field, f('S1'));
    expect(back.field, f('S20'));
  });

  test('confidence bins compare the promise with the result', () {
    EvaluationSample sample(double? confidence, {bool right = true}) =>
        EvaluationSample(
          predicted: DartField.singleOf(1),
          actual: DartField.singleOf(right ? 1 : 20),
          method: 'classic',
          confidence: confidence,
        );
    final bins = confidenceBins([
      sample(0.6),
      sample(0.68, right: false),
      sample(0.95),
      sample(1),
      sample(null),
    ]);
    expect(bins.map((b) => (b.from, b.to, b.count, b.correct)), [
      (0.6, 0.7, 2, 1),
      (0.95, 1.0, 2, 2),
    ]);
    expect(bins.first.meanConfidence, closeTo(0.64, 1e-9));
    expect(bins.first.accuracy, 0.5);
  });
}
