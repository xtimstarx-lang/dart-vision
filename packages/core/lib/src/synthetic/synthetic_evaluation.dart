import 'dart:math' as math;

import '../board/board_point.dart';
import '../evaluation/evaluation.dart';
import '../vision/board_view.dart';
import '../vision/classic_detector.dart';
import '../vision/gray_frame.dart';
import '../vision/vision_config.dart';
import 'synthetic_board.dart';
import 'synthetic_camera.dart';

/// One combination of camera position and light for [evaluateSynthetic].
class SyntheticSetup {
  /// Creates a setup.
  const SyntheticSetup(
    this.name, {
    this.distance = 700,
    this.angleDegrees = 45,
    this.sideDegrees = 200,
    this.lamp,
  });

  /// Short name for tables.
  final String name;

  /// Distance camera–bull in mm.
  final double distance;

  /// Angle between the line of sight and the board's normal.
  final double angleDegrees;

  /// Direction on the board (clockwise from 12) from which the camera
  /// looks; 180 = straight from below.
  final double sideDegrees;

  /// Light that casts shadows, if any.
  final SyntheticLamp? lamp;

  /// The camera of this setup.
  SyntheticCamera get camera => SyntheticCamera.placed(
    distance: distance,
    angleDegrees: angleDegrees,
    sideDegrees: sideDegrees,
  );

  /// Four camera positions, each with four kinds of light.
  static List<SyntheticSetup> get all => [
    for (final (name, distance, angle, side) in const [
      ('70 cm, 45°, unten', 700.0, 45.0, 200.0),
      ('60 cm, 40°, unten seitlich', 600.0, 40.0, 160.0),
      ('80 cm, 55°, seitlich', 800.0, 55.0, 250.0),
      ('65 cm, 30°, unten', 650.0, 30.0, 180.0),
    ])
      for (final (light, lamp) in const [
        ('ohne Schatten', null),
        ('Lampe oben', SyntheticLamp()),
        ('Lampe seitlich', SyntheticLamp(slopeX: -0.5, slopeY: 0)),
        (
          'Schatten gegenüber',
          SyntheticLamp(slopeX: 0, slopeY: -0.6, strength: 0.4),
        ),
      ])
        SyntheticSetup(
          '$name, $light',
          distance: distance,
          angleDegrees: angle,
          sideDegrees: side,
          lamp: lamp,
        ),
  ];
}

/// Result of [evaluateSynthetic] for one setup. SYNTHETIC: says how well the
/// algorithm does on drawn pictures, nothing about a real board.
class SyntheticResult {
  /// Creates a result.
  const SyntheticResult({
    required this.setup,
    required this.report,
    required this.samples,
    required this.errorsMm,
    required this.uncertain,
    required this.wrongButSure,
    required this.extra,
    required this.meanMillis,
  });

  /// Camera and light.
  final SyntheticSetup setup;

  /// Accuracy.
  final EvaluationReport report;

  /// Every dart that was found.
  final List<EvaluationSample> samples;

  /// Tip errors in mm, sorted.
  final List<double> errorsMm;

  /// Darts below the confidence threshold (marked yellow in the app).
  final int uncertain;

  /// Darts with a wrong field that would *not* be marked.
  final int wrongButSure;

  /// Darts found besides the one that was thrown.
  final int extra;

  /// Mean time per throw on this machine.
  final double meanMillis;

  /// The [q] quantile (0–1) of the tip error.
  double? errorQuantile(double q) =>
      errorsMm.isEmpty ? null : errorsMm[((errorsMm.length - 1) * q).round()];

  /// CSV header for [toCsv].
  static const csvHeader =
      'aufbau,wuerfe,nicht_gefunden,feld_richtig,anteil_richtig,'
      'fehler_mm_median,fehler_mm_p95,fehler_mm_max,ueber_2mm,'
      'unsicher,falsch_aber_sicher,zusaetzlich,ms_pro_wurf';

  /// One CSV line.
  String toCsv() {
    String mm(double q) => errorQuantile(q)?.toStringAsFixed(2) ?? '';
    return [
      '"${setup.name}"',
      report.count + report.missed,
      report.missed,
      report.fieldCorrect,
      report.fieldAccuracyOfAll.toStringAsFixed(3),
      mm(0.5),
      mm(0.95),
      mm(1),
      errorsMm.where((e) => e > 2).length,
      uncertain,
      wrongButSure,
      extra,
      meanMillis.toStringAsFixed(0),
    ].join(',');
  }
}

/// Throws [throws] random SYNTHETIC darts in [setup] and compares what the
/// classic detection finds with the truth. Up to two darts already stick in
/// the board, the darts lean by up to 12°, their colours vary, and the
/// brightness changes a little from picture to picture.
SyntheticResult evaluateSynthetic(
  SyntheticSetup setup, {
  int throws = 40,
  int seed = 5,
  double noiseSigma = 3,
  VisionConfig config = const VisionConfig(),
}) {
  final random = math.Random(seed);
  final board = SyntheticBoard(setup.camera, noiseSigma: noiseSigma, seed: 3);
  final detector = ClassicDetector(
    BoardView(board.calibration),
    config: config,
  );
  SyntheticDart dart() => SyntheticDart(
    BoardPoint.polar(
      168 * math.sqrt(random.nextDouble()),
      random.nextDouble() * 360,
    ),
    tiltDegrees: random.nextDouble() * 12,
    tiltTowards: random.nextDouble() * 360,
    style: const [
      DartStyle.bright,
      DartStyle.dark,
      DartStyle.medium,
    ][random.nextInt(3)],
  );
  // The app compares the mean of a few still frames.
  GrayFrame still(List<SyntheticDart> darts, double gain, double offset) =>
      GrayFrame.mean([
        for (var i = 0; i < config.stillFrames; i++)
          detector.view.cropOf(
            board.render(
              darts: darts,
              lamp: setup.lamp,
              gain: gain,
              offset: offset,
            ),
          ),
      ]);

  final samples = <EvaluationSample>[];
  final errors = <double>[];
  var missed = 0;
  var uncertain = 0;
  var wrongButSure = 0;
  var extra = 0;
  var micros = 0;
  for (var i = 0; i < throws; i++) {
    final old = [for (var k = random.nextInt(3); k > 0; k--) dart()];
    final thrown = dart();
    final result = detector.analyze(
      still(old, 1, 0),
      still(
        [...old, thrown],
        0.97 + random.nextDouble() * 0.06,
        random.nextDouble() * 6 - 3,
      ),
    );
    micros += result.differenceMicros + result.searchMicros;
    if (result.darts.isEmpty) {
      missed++;
      continue;
    }
    extra += result.darts.length - 1;
    final found = result.darts.first;
    final error = found.point.distanceTo(thrown.tip);
    errors.add(error);
    if (found.confidence < config.minConfidence) {
      uncertain++;
    } else if (found.field != thrown.field) {
      wrongButSure++;
    }
    samples.add(
      EvaluationSample(
        predicted: found.field,
        actual: thrown.field,
        method: 'classic',
        errorMm: error,
        confidence: found.confidence,
        source: 'SYNTHETISCH ${setup.name}#$i',
      ),
    );
  }
  return SyntheticResult(
    setup: setup,
    report: EvaluationReport.of(samples, missed: missed),
    samples: samples,
    errorsMm: errors..sort(),
    uncertain: uncertain,
    wrongButSure: wrongButSure,
    extra: extra,
    meanMillis: micros / 1000 / throws,
  );
}
