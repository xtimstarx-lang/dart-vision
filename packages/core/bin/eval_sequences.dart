// Runs the vision pipeline and the throw state machine over recorded
// frames and prints one CSV line per frame plus a summary.
//
//   dart run bin/eval_sequences.dart <folder | export.zip> [config.json]
//
// <folder>: a sequence (sequence.json and PGM frames, see SequenceWriter).
// <export.zip>: an export of the app's recording mode; all its sequences
// are processed, and the dart detection runs again over the pictures before
// and after every labelled capture.
import 'dart:convert';
import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.length > 2) {
    stderr.writeln(
      'Aufruf: dart run bin/eval_sequences.dart <Ordner|Export.zip> '
      '[config.json]',
    );
    exitCode = 64;
    return;
  }
  VisionConfig? config;
  if (args.length == 2) {
    config = VisionConfig.fromJson(
      jsonDecode(File(args[1]).readAsStringSync()) as Map<String, Object?>,
    );
  }
  try {
    stderr.writeln(await evaluatePath(args[0], stdout, config: config));
  } on FileSystemException catch (e) {
    stderr.writeln('${e.message}: ${e.path}');
    exitCode = 66;
  }
}
