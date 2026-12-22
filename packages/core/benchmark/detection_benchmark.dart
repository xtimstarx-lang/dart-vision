// Measures the parts of the dart detection on SYNTHETIC pictures (720p).
//
//   dart run benchmark/detection_benchmark.dart
//
// The numbers describe the machine this runs on, not a phone; the app's
// debug screen shows the times on the phone.
import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';

void main() {
  final board = SyntheticBoard(SyntheticCamera.placed());
  final calibration = board.calibration.withAnchors(board.render());
  final view = BoardView(calibration);
  final detector = ClassicDetector(view);
  final dart = SyntheticDart(BoardPoint.polar(103, 0), tiltDegrees: 5);
  const lamp = SyntheticLamp();
  final frame = board.render(darts: [dart], lamp: lamp);
  final before = view.cropOf(board.render(lamp: lamp));
  final after = view.cropOf(frame);

  void measure(String name, int runs, void Function() work) {
    final stats = DurationStats(capacity: runs);
    for (var i = -runs ~/ 5; i < runs; i++) {
      final watch = Stopwatch()..start();
      work();
      if (i >= 0) stats.add(watch.elapsedMicroseconds);
    }
    stdout.writeln(
      '${name.padRight(44)} mean ${(stats.mean / 1000).toStringAsFixed(3)} ms, '
      'p95 ${(stats.p95 / 1000).toStringAsFixed(3)} ms',
    );
  }

  stdout.writeln('Analysed part: ${view.crop.width}x${view.crop.height}');
  late ChangeImage change;
  measure('difference image, thresholds, areas', 60, () {
    change = ChangeImage.compute(
      reference: before.bytes,
      current: after.bytes,
      width: view.crop.width,
      height: view.crop.height,
      region: view.mask,
      regionCount: view.maskCount,
    );
  });
  stdout.writeln('  ${change.blobs.length} area(s)');
  measure('whole comparison, one dart with shadow', 40, () {
    detector.analyze(before, after);
  });
  measure('phone moved? (correlation of the anchors)', 40, () {
    calibration.anchors!.measure(frame);
  });
  measure('homography: 1000 points to the board', 200, () {
    for (var i = 0; i < 1000; i++) {
      calibration.imageToBoard.toBoard(ImagePoint(i * 1.2, i * 0.7));
    }
  });
  measure('geometry of the view (once per calibration)', 20, () {
    BoardView(calibration);
  });
}
