// Runs the vision pipeline over a recorded sequence (folder with
// sequence.json and PGM frames, see SequenceWriter) and prints one CSV line
// per frame plus a summary.
//
//   dart run bin/eval_sequences.dart <folder> [config.json]
//
// From M6 on this also compares detected darts with the labels.
import 'dart:convert';
import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.length > 2) {
    stderr.writeln(
      'Aufruf: dart run bin/eval_sequences.dart <Ordner> [config.json]',
    );
    exitCode = 64;
    return;
  }
  final dir = Directory(args[0]);
  if (!File('${dir.path}/sequence.json').existsSync()) {
    stderr.writeln('Keine sequence.json in ${dir.path}');
    exitCode = 66;
    return;
  }
  var config = const VisionConfig();
  if (args.length == 2) {
    config = VisionConfig.fromJson(
      jsonDecode(File(args[1]).readAsStringSync()) as Map<String, Object?>,
    );
  }

  final pipeline = VisionPipeline(config: config);
  final timing = DurationStats(capacity: 1 << 20);
  var frames = 0;
  var moving = 0;
  stdout.writeln('frame,t_ms,motion,threshold,noise,shift,moving,proc_us');
  int? first;
  await for (final frame in SequenceFrameSource(dir).frames) {
    first ??= frame.timestampMicros;
    final r = pipeline.process(frame);
    final m = r.motion;
    timing.add(r.processingMicros);
    if (m.isMoving) moving++;
    stdout.writeln(
      [
        frames,
        ((frame.timestampMicros - first) / 1000).toStringAsFixed(1),
        m.motion.toStringAsFixed(5),
        m.threshold,
        m.noise,
        m.shift,
        m.isMoving ? 1 : 0,
        r.processingMicros,
      ].join(','),
    );
    frames++;
  }
  stderr.writeln(
    '$frames Bilder, $moving mit Bewegung; Verarbeitung im Mittel '
    '${(timing.mean / 1000).toStringAsFixed(2)} ms, p95 '
    '${(timing.p95 / 1000).toStringAsFixed(2)} ms',
  );
}
