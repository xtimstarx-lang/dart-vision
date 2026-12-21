import 'dart:ui' as ui;

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:material_ui/material_ui.dart';

import 'frame_painting.dart';

/// Colours of the calibration screen, chosen to stand out on a gray
/// camera picture.
abstract final class CalibrationColors {
  /// Projected wires.
  static const wires = Color(0xE600E5FF);

  /// Tapped points.
  static const point = Color(0xFFFFC400);

  /// The selected point.
  static const selected = Color(0xFFFF4081);
}

/// Label of point [i]: K1–K4, then the bull.
String calibrationPointLabel(int i, String bull) => i < 4 ? 'K${i + 1}' : bull;

/// Draws the frozen frame upright, the wire model of the current
/// calibration and the tapped points.
class CalibrationPainter extends CustomPainter {
  /// Creates the painter.
  CalibrationPainter({
    required this.rotation,
    required this.image,
    required this.points,
    required this.selected,
    required this.wires,
    required this.bullLabel,
  });

  /// Turn between frame and screen.
  final DisplayRotation rotation;

  /// The frozen frame; `null` while it is being prepared.
  final ui.Image? image;

  /// Tapped points (sensor pixels).
  final List<ImagePoint> points;

  /// Index of the selected point.
  final int? selected;

  /// Wire model of the calibration, if the points pass the checks.
  final WireModel? wires;

  /// Label of the fifth point.
  final String bullLabel;

  @override
  void paint(Canvas canvas, Size size) {
    final m = FrameMapping(rotation, size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF303030),
    );
    final img = image;
    if (img != null) paintFrame(canvas, m, img);
    final w = wires;
    if (w != null) paintWires(canvas, m, w, CalibrationColors.wires);
    for (var i = 0; i < points.length; i++) {
      _point(canvas, m.toWidget(points[i]), i);
    }
  }

  void _point(Canvas canvas, Offset o, int i) {
    final color = i == selected
        ? CalibrationColors.selected
        : CalibrationColors.point;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    // A thin cross with a gap in the middle, so the spot itself stays
    // visible in the magnifier.
    const gap = 2.5;
    const arm = 11.0;
    canvas
      ..drawLine(o.translate(-arm, 0), o.translate(-gap, 0), paint)
      ..drawLine(o.translate(gap, 0), o.translate(arm, 0), paint)
      ..drawLine(o.translate(0, -arm), o.translate(0, -gap), paint)
      ..drawLine(o.translate(0, gap), o.translate(0, arm), paint)
      ..drawCircle(o, 7, paint);
    final tp = TextPainter(
      text: TextSpan(
        text: calibrationPointLabel(i, bullLabel),
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
          shadows: const [Shadow(blurRadius: 2)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, o.translate(9, -9 - tp.height));
    tp.dispose();
  }

  @override
  bool shouldRepaint(CalibrationPainter old) => true;
}
