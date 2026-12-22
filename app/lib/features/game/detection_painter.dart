import 'dart:math' as math;

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:material_ui/material_ui.dart';

import '../calibration/frame_painting.dart';

/// Colours of the detection overlays.
abstract final class DetectionColors {
  /// A dart that was found with enough confidence.
  static const sure = Color(0xFF4CE07A);

  /// A dart that should be checked.
  static const uncertain = Color(0xFFFFC107);

  /// Text on [uncertain].
  static const onUncertain = Color(0xFF231A00);

  /// Expected dart direction from the camera model.
  static const expected = Color(0xFF64B5F6);

  /// Changed pixels.
  static const changed = Color(0xFFE040FB);
}

/// Draws wires and detected darts over the live preview.
class DetectionPainter extends CustomPainter {
  /// Creates the painter.
  DetectionPainter({
    required this.wires,
    required this.rotation,
    required this.darts,
    required this.wireColor,
    required this.minConfidence,
  });

  /// Projected board.
  final WireModel wires;

  /// Turn between frame and screen.
  final DisplayRotation rotation;

  /// Detected darts.
  final List<DetectedDart> darts;

  /// Colour of the wires.
  final Color wireColor;

  /// Darts below this confidence are drawn in another colour.
  final double minConfidence;

  @override
  void paint(Canvas canvas, Size size) {
    final m = FrameMapping(rotation, size);
    paintWires(canvas, m, wires, wireColor, strokeWidth: 0.8, labels: false);
    for (final d in darts) {
      paintDart(canvas, m, d, minConfidence: minConfidence);
    }
  }

  @override
  bool shouldRepaint(DetectionPainter old) =>
      old.wires != wires ||
      old.rotation != rotation ||
      old.darts != darts ||
      old.wireColor != wireColor ||
      old.minConfidence != minConfidence;
}

/// Marks the tip of [d] with a ring and its axis with a line of [length]
/// frame pixels; with [expected] also the direction from the camera model.
void paintDart(
  Canvas canvas,
  FrameMapping m,
  DetectedDart d, {
  required double minConfidence,
  double length = 60,
  bool expected = false,
}) {
  final color = d.confidence < minConfidence
      ? DetectionColors.uncertain
      : DetectionColors.sure;
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..color = color;
  final tip = m.toWidget(d.tip);
  Offset along(({double x, double y}) v, double s) =>
      m.toWidget(ImagePoint(d.tip.x + v.x * s, d.tip.y + v.y * s));
  if (expected) {
    canvas.drawLine(
      tip,
      along(d.expectedDirection, length),
      Paint()
        ..strokeWidth = 1.5
        ..color = DetectionColors.expected,
    );
  }
  canvas
    ..drawLine(tip, along(d.direction, length), paint)
    ..drawCircle(tip, math.max(4, m.size.shortestSide / 40), paint);
}
