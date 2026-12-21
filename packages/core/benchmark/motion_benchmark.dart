// Measures the motion pipeline on SYNTHETIC noise frames.
//
//   dart run benchmark/motion_benchmark.dart
//
// The numbers describe the machine this runs on (e.g. the cloud development
// container), not a phone. Phone measurements come from the app's debug
// screen.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';

void main() {
  for (final (w, h) in [(1280, 720), (1920, 1080)]) {
    final random = math.Random(1);
    final frames = [
      for (var i = 0; i < 8; i++)
        GrayFrame(
          width: w,
          height: h,
          bytes: Uint8List.fromList([
            for (var p = 0; p < w * h; p++) 100 + random.nextInt(5),
          ]),
          timestampMicros: i * 33333,
        ),
    ];
    final pipeline = VisionPipeline();
    for (var i = 0; i < 30; i++) {
      pipeline.process(frames[i % frames.length]); // warm-up (JIT)
    }
    final stats = DurationStats(capacity: 300);
    for (var i = 0; i < 300; i++) {
      final f = frames[i % frames.length];
      stats.add(
        pipeline.process(f.withTimestamp((30 + i) * 33333)).processingMicros,
      );
    }
    final mean = stats.mean / 1000;
    stdout.writeln(
      '${w}x$h → motion on ${pipeline.motionDetector.width}x'
      '${pipeline.motionDetector.height}: '
      'mean ${mean.toStringAsFixed(2)} ms, '
      'p95 ${(stats.p95 / 1000).toStringAsFixed(2)} ms, '
      'max ${(stats.max / 1000).toStringAsFixed(2)} ms '
      '(≈ ${(1000 / mean).round()} frames/s possible)',
    );
  }
}
