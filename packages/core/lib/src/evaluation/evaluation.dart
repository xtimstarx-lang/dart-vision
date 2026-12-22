import 'dart:math' as math;

import '../board/dart_field.dart';
import '../game/game_event.dart';
import '../recording/recording_session.dart';

/// The ring of a field, to tell "right segment, wrong ring" from "wrong
/// segment". Inner and outer single area are not told apart (a
/// [DartField] does not know where in the single area the dart is).
enum Ring {
  /// Outside the double ring.
  miss,

  /// Single area.
  single,

  /// Double ring.
  double,

  /// Triple ring.
  triple,

  /// Outer bull (25).
  outerBull,

  /// Bull (50).
  bull,
}

/// The ring of [f].
Ring ringOf(DartField f) {
  if (f == DartField.miss) return Ring.miss;
  if (f == DartField.bull) return Ring.bull;
  if (f == DartField.outerBull) return Ring.outerBull;
  if (f.isTriple) return Ring.triple;
  if (f.isDouble) return Ring.double;
  return Ring.single;
}

/// Whether [a] and [b] lie in the same segment. Both bull fields count as
/// one "segment", as do two misses.
bool sameSegment(DartField a, DartField b) {
  final sa = a.segment;
  final sb = b.segment;
  if (sa != null || sb != null) return sa == sb;
  final ra = ringOf(a);
  final rb = ringOf(b);
  final bullA = ra == Ring.bull || ra == Ring.outerBull;
  final bullB = rb == Ring.bull || rb == Ring.outerBull;
  return bullA == bullB;
}

/// One dart with prediction and truth.
class EvaluationSample {
  /// Creates a sample.
  const EvaluationSample({
    required this.predicted,
    required this.actual,
    required this.method,
    this.errorMm,
    this.latencyMs,
    this.confidence,
    this.source = '',
  });

  /// What the detection said.
  final DartField predicted;

  /// What it really was (label or the field after correction).
  final DartField actual;

  /// `classic`, `ml` or `combined`.
  final String method;

  /// Distance between predicted and labelled tip on the board, if both are
  /// known.
  final double? errorMm;

  /// Time from the end of the motion to the result.
  final int? latencyMs;

  /// Confidence 0–1.
  final double? confidence;

  /// Where the sample comes from, e.g. `s-2026-12-21-01#12`.
  final String source;
}

/// How often one field was taken for another.
class Confusion {
  /// Creates an entry.
  const Confusion(this.predicted, this.actual, this.count);

  /// Predicted field.
  final DartField predicted;

  /// Actual field.
  final DartField actual;

  /// Number of darts.
  final int count;
}

/// Accuracy figures over a set of darts (spec section M5).
class EvaluationReport {
  EvaluationReport._({
    required this.count,
    required this.missed,
    required this.fieldCorrect,
    required this.segmentCorrect,
    required this.ringCorrect,
    required this.confusions,
    required this.meanErrorMm,
    required this.errorSamples,
    required this.meanLatencyMs,
    required this.p95LatencyMs,
  });

  /// Computes the figures for [samples]. [missed] is the number of further
  /// darts the detection did not find at all.
  factory EvaluationReport.of(
    List<EvaluationSample> samples, {
    int missed = 0,
  }) {
    var field = 0;
    var segment = 0;
    var ring = 0;
    final wrong = <(String, String), int>{};
    final errors = <double>[];
    final latencies = <int>[];
    for (final s in samples) {
      if (s.predicted == s.actual) field++;
      if (sameSegment(s.predicted, s.actual)) segment++;
      if (ringOf(s.predicted) == ringOf(s.actual)) ring++;
      if (s.predicted != s.actual) {
        final key = (s.predicted.label, s.actual.label);
        wrong[key] = (wrong[key] ?? 0) + 1;
      }
      if (s.errorMm != null) errors.add(s.errorMm!);
      if (s.latencyMs != null) latencies.add(s.latencyMs!);
    }
    final confusions =
        [
          for (final MapEntry(key: (p, a), value: n) in wrong.entries)
            Confusion(DartField.parse(p), DartField.parse(a), n),
        ]..sort((x, y) {
          final byCount = y.count.compareTo(x.count);
          if (byCount != 0) return byCount;
          return '${x.predicted.label}>${x.actual.label}'.compareTo(
            '${y.predicted.label}>${y.actual.label}',
          );
        });
    latencies.sort();
    return EvaluationReport._(
      count: samples.length,
      missed: missed,
      fieldCorrect: field,
      segmentCorrect: segment,
      ringCorrect: ring,
      confusions: confusions,
      meanErrorMm: errors.isEmpty
          ? null
          : errors.reduce((a, b) => a + b) / errors.length,
      errorSamples: errors.length,
      meanLatencyMs: latencies.isEmpty
          ? null
          : latencies.reduce((a, b) => a + b) / latencies.length,
      p95LatencyMs: latencies.isEmpty
          ? null
          : latencies[math.min(
              latencies.length - 1,
              (0.95 * latencies.length).ceil() - 1,
            )],
    );
  }

  /// Number of darts with a prediction.
  final int count;

  /// Number of darts the detection did not find.
  final int missed;

  /// Darts with exactly the right field.
  final int fieldCorrect;

  /// Darts in the right segment (any ring).
  final int segmentCorrect;

  /// Darts in the right ring (any segment).
  final int ringCorrect;

  /// Wrong fields, most frequent first.
  final List<Confusion> confusions;

  /// Mean tip error on the board (darts with a labelled tip only).
  final double? meanErrorMm;

  /// Darts behind [meanErrorMm].
  final int errorSamples;

  /// Mean latency.
  final double? meanLatencyMs;

  /// 95th percentile of the latency.
  final int? p95LatencyMs;

  double _share(int n) => count == 0 ? 0 : n / count;

  /// Share of *all* darts, missed ones included, with the right field.
  double get fieldAccuracyOfAll =>
      count + missed == 0 ? 0 : fieldCorrect / (count + missed);

  /// Share of darts with the right field.
  double get fieldAccuracy => _share(fieldCorrect);

  /// Share of darts in the right segment.
  double get segmentAccuracy => _share(segmentCorrect);

  /// Share of darts in the right ring.
  double get ringAccuracy => _share(ringCorrect);

  /// The figures as CSV (`metric,value`).
  String summaryCsv() {
    String n(double? v, [int digits = 4]) => v?.toStringAsFixed(digits) ?? '';
    final lines = [
      'metric,value',
      'darts,$count',
      if (missed > 0) ...[
        'missed_darts,$missed',
        'field_accuracy_of_all,${n(fieldAccuracyOfAll)}',
      ],
      'field_accuracy,${n(fieldAccuracy)}',
      'segment_accuracy,${n(segmentAccuracy)}',
      'ring_accuracy,${n(ringAccuracy)}',
      'mean_error_mm,${n(meanErrorMm, 2)}',
      'error_samples,$errorSamples',
      'mean_latency_ms,${n(meanLatencyMs, 1)}',
      'p95_latency_ms,${p95LatencyMs ?? ''}',
      for (final c in confusions.take(10))
        'confusion_${c.predicted.label}_as_${c.actual.label},${c.count}',
    ];
    return '${lines.join('\n')}\n';
  }

  /// One CSV line per dart.
  static String samplesCsv(List<EvaluationSample> samples) {
    final b = StringBuffer(
      'source,method,predicted,actual,field_ok,segment_ok,ring_ok,'
      'error_mm,latency_ms,confidence\n',
    );
    for (final s in samples) {
      b.writeln(
        [
          s.source,
          s.method,
          s.predicted.label,
          s.actual.label,
          if (s.predicted == s.actual) 1 else 0,
          if (sameSegment(s.predicted, s.actual)) 1 else 0,
          if (ringOf(s.predicted) == ringOf(s.actual)) 1 else 0,
          s.errorMm?.toStringAsFixed(2) ?? '',
          s.latencyMs ?? '',
          s.confidence?.toStringAsFixed(3) ?? '',
        ].join(','),
      );
    }
    return b.toString();
  }
}

/// Samples from the labelled captures of [session] that have predictions.
/// Prediction k belongs to labelled dart k of the same capture.
List<EvaluationSample> samplesFromSession(RecordingSession session) {
  final h = session.meta.calibration.imageToBoard;
  final out = <EvaluationSample>[];
  for (final c in session.captures) {
    final label = c.label;
    if (label == null) continue;
    final n = math.min(label.darts.length, c.predictions.length);
    for (var k = 0; k < n; k++) {
      final truth = label.darts[k];
      final p = c.predictions[k];
      double? error;
      if (truth.tip != null && p.tip != null) {
        final a = h.toBoard(truth.tip!);
        final b = h.toBoard(p.tip!);
        if (a != null && b != null) error = a.distanceTo(b);
      }
      out.add(
        EvaluationSample(
          predicted: p.field,
          actual: truth.field,
          method: p.method,
          errorMm: error,
          latencyMs: p.latencyMs,
          confidence: p.confidence,
          source: '${session.meta.sessionId}#${c.id}',
        ),
      );
    }
  }
  return out;
}

/// Samples from the darts of a match that were detected (and possibly
/// corrected afterwards): prediction against the final field.
List<EvaluationSample> samplesFromEvents(
  List<GameEvent> events, {
  String source = '',
}) => [
  for (final (i, e) in events.indexed)
    if (e is DartThrown && e.prediction != null)
      EvaluationSample(
        predicted: e.prediction!.field,
        actual: e.field,
        method: e.prediction!.method,
        latencyMs: e.prediction!.latencyMs,
        confidence: e.prediction!.confidence,
        source: '$source#$i',
      ),
];

/// How often predictions with a similar confidence were right. If the
/// confidence is honest, [accuracy] is close to [meanConfidence].
class ConfidenceBin {
  /// Creates a bin for confidences from [from] up to, not including, [to].
  const ConfidenceBin({
    required this.from,
    required this.to,
    required this.count,
    required this.correct,
    required this.meanConfidence,
  });

  /// Lower limit.
  final double from;

  /// Upper limit (1 belongs to the last bin).
  final double to;

  /// Predictions in the bin.
  final int count;

  /// Those with the right field.
  final int correct;

  /// Mean confidence of the predictions.
  final double meanConfidence;

  /// Share of right fields.
  double get accuracy => correct / count;
}

/// Sorts [samples] by confidence into bins between [limits] (ascending);
/// empty bins and samples without a confidence are left out.
List<ConfidenceBin> confidenceBins(
  Iterable<EvaluationSample> samples, {
  List<double> limits = const [0, 0.5, 0.6, 0.7, 0.8, 0.9, 0.95, 1],
}) {
  final bins = <ConfidenceBin>[];
  for (var i = 0; i + 1 < limits.length; i++) {
    final last = i + 2 == limits.length;
    var count = 0;
    var correct = 0;
    var sum = 0.0;
    for (final s in samples) {
      final c = s.confidence;
      if (c == null || c < limits[i] || (!last && c >= limits[i + 1])) continue;
      count++;
      sum += c;
      if (s.predicted == s.actual) correct++;
    }
    if (count == 0) continue;
    bins.add(
      ConfidenceBin(
        from: limits[i],
        to: limits[i + 1],
        count: count,
        correct: correct,
        meanConfidence: sum / count,
      ),
    );
  }
  return bins;
}
