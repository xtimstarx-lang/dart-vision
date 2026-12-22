// Measures the classic dart detection on SYNTHETIC pictures: random darts
// in front of four cameras with four kinds of light each. One CSV line per
// combination on stdout, a summary and how honest the confidence is on
// stderr.
//
//   dart run bin/eval_synthetic.dart [throws per combination] [seed]
//       [config.json]
//
// Thresholds were tuned with seed 5; use another one for numbers that go
// into the thesis.
import 'dart:convert';
import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';

void main(List<String> args) {
  final throws = args.isEmpty ? 40 : int.tryParse(args[0]);
  final seed = args.length < 2 ? 5 : int.tryParse(args[1]);
  if (throws == null || throws < 1 || seed == null || args.length > 3) {
    stderr.writeln(
      'Aufruf: dart run bin/eval_synthetic.dart [Würfe] [Startwert] '
      '[config.json]',
    );
    exitCode = 64;
    return;
  }
  final config = args.length < 3
      ? const VisionConfig()
      : VisionConfig.fromJson(
          jsonDecode(File(args[2]).readAsStringSync()) as Map<String, Object?>,
        );
  stdout.writeln(SyntheticResult.csvHeader);
  var correct = 0;
  var total = 0;
  final samples = <EvaluationSample>[];
  for (final setup in SyntheticSetup.all) {
    final r = evaluateSynthetic(
      setup,
      throws: throws,
      seed: seed,
      config: config,
    );
    stdout.writeln(r.toCsv());
    correct += r.report.fieldCorrect;
    total += r.report.count + r.report.missed;
    samples.addAll(r.samples);
  }
  stderr.writeln(
    'SYNTHETISCH: $correct von $total Feldern richtig '
    '(${(100 * correct / total).toStringAsFixed(1)} %)',
  );
  String percent(double v) => '${(100 * v).toStringAsFixed(1)} %';
  stderr.writeln('Konfidenz: angegeben / tatsächlich richtig');
  for (final b in confidenceBins(samples)) {
    stderr.writeln(
      '  ${b.from}–${b.to}: ${percent(b.meanConfidence)} / '
      '${percent(b.accuracy)} (${b.correct} von ${b.count})',
    );
  }
}
