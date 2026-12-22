import 'dart:io';

import '../evaluation/evaluation.dart';
import '../recording/recording_session.dart';
import '../vision/frame_sequence.dart';
import '../vision/gray_frame.dart';
import '../vision/throughput.dart';
import '../vision/throw_state_machine.dart';
import '../vision/vision_config.dart';
import '../vision/vision_pipeline.dart';
import 'session_replay.dart';

/// Runs the pipeline and the throw state machine over recorded frames and
/// writes one CSV line per frame (used by `bin/eval_sequences.dart`).
class SequenceEvaluator {
  /// Creates the evaluator writing CSV lines to [out].
  SequenceEvaluator(this.config, this.out) {
    out.writeln(header);
  }

  /// CSV header.
  static const header =
      'sequence,frame,t_ms,motion,threshold,noise,shift,moving,phase,'
      'signal,proc_us';

  /// Settings for pipeline and state machine.
  final VisionConfig config;

  /// Where the CSV goes.
  final StringSink out;

  /// Processing time per frame over all sequences.
  final DurationStats timing = DurationStats(capacity: 1 << 20);

  /// Frames processed.
  int frames = 0;

  /// Frames with motion.
  int moving = 0;

  /// "Motion settled" signals (one per throw or pull in M5).
  int settled = 0;

  /// Processes one sequence named [name].
  Future<void> run(String name, Stream<GrayFrame> source) async {
    final pipeline = VisionPipeline(config: config);
    final machine = ThrowStateMachine(config);
    int? first;
    var i = 0;
    await for (final frame in source) {
      first ??= frame.timestampMicros;
      final r = pipeline.process(frame);
      final m = r.motion;
      final signal = machine.update(m);
      timing.add(r.processingMicros);
      frames++;
      if (m.isMoving) moving++;
      if (signal is MotionSettled) settled++;
      out.writeln(
        [
          name,
          i++,
          ((frame.timestampMicros - first) / 1000).toStringAsFixed(1),
          m.motion.toStringAsFixed(5),
          m.threshold,
          m.noise,
          m.shift,
          m.isMoving ? 1 : 0,
          machine.phase.name,
          switch (signal) {
            MotionStarted() => 'started',
            MotionSettled() => 'settled',
            null => '',
          },
          r.processingMicros,
        ].join(','),
      );
    }
  }

  /// One line for the end.
  String summary() =>
      '$frames Bilder, $moving mit Bewegung, $settled Würfe/Ruhephasen; '
      'Verarbeitung im Mittel ${(timing.mean / 1000).toStringAsFixed(2)} ms, '
      'p95 ${(timing.p95 / 1000).toStringAsFixed(2)} ms';
}

/// Evaluates a sequence folder or an export ZIP; returns the text for
/// stderr. With a ZIP, the settings come from the export unless [config]
/// is given. The report compares the labels first with the predictions the
/// app made while recording, then with the detection run again on the stored
/// pictures (with the current code and settings).
Future<String> evaluatePath(
  String path,
  StringSink out, {
  VisionConfig? config,
}) async {
  if (path.endsWith('.zip')) {
    final archive = ExportArchive.read(File(path));
    final session = archive.session;
    final eval = SequenceEvaluator(config ?? session.meta.visionConfig, out);
    for (final folder in archive.sequenceFolders) {
      final frames = framesFromSequenceFiles(archive.filesIn(folder));
      await eval.run(folder.split('/').last, Stream.fromIterable(frames));
    }
    final report = EvaluationReport.of(samplesFromSession(session));
    return [
      'Sitzung ${session.meta.sessionId}: ${session.captures.length} '
          'Aufnahmen, ${session.labeledCount} gelabelt, '
          '${archive.throws.length} Darts in throws.jsonl, '
          '${archive.sequenceFolders.length} Bildfolgen',
      eval.summary(),
      if (report.count == 0)
        'Keine Vorhersagen vom Handy zum Vergleichen.'
      else
        'Vorhersagen vom Handy:\n${report.summaryCsv().trim()}',
      if (session.captures.any((c) => c.label != null))
        replaySession(session, archive.fileOrNull, config: config).summary(),
    ].join('\n');
  }
  final dir = Directory(path);
  if (!File('${dir.path}/sequence.json').existsSync()) {
    throw FileSystemException('Keine sequence.json', dir.path);
  }
  final eval = SequenceEvaluator(config ?? const VisionConfig(), out);
  await eval.run(
    dir.uri.pathSegments.where((s) => s.isNotEmpty).last,
    SequenceFrameSource(dir).frames,
  );
  return eval.summary();
}
