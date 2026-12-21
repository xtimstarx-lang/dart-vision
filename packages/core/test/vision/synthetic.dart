import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';

/// SYNTHETIC test frames (not camera images): a gray background with
/// Gaussian-like sensor noise and optional bright rectangles.
class SyntheticScene {
  /// Creates a scene; [seed] makes the noise reproducible.
  SyntheticScene({
    this.width = 640,
    this.height = 360,
    this.background = 100,
    this.noiseSigma = 2,
    int seed = 1,
  }) : _random = math.Random(seed);

  final int width;
  final int height;
  final int background;
  final double noiseSigma;
  final math.Random _random;

  /// Approximately normal noise (sum of 4 uniform values, scaled).
  double _noise() {
    var s = 0.0;
    for (var i = 0; i < 4; i++) {
      s += _random.nextDouble();
    }
    return (s - 2) * noiseSigma * math.sqrt(3);
  }

  /// One frame with the given rectangles (x, y, w, h, brightness).
  GrayFrame frame({
    int timestampMicros = 0,
    List<(int, int, int, int, int)> rects = const [],
  }) {
    final bytes = Uint8List(width * height);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = (background + _noise()).round().clamp(0, 255);
    }
    for (final (rx, ry, rw, rh, value) in rects) {
      for (var y = math.max(0, ry); y < math.min(height, ry + rh); y++) {
        for (var x = math.max(0, rx); x < math.min(width, rx + rw); x++) {
          bytes[y * width + x] = (value + _noise()).round().clamp(0, 255);
        }
      }
    }
    return GrayFrame(
      width: width,
      height: height,
      bytes: bytes,
      timestampMicros: timestampMicros,
    );
  }
}

/// Microseconds of frame [i] at 30 frames per second.
int at30fps(int i) => i * 33333;
