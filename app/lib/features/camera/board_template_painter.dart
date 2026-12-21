import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Two guide circles over the camera preview: the board (up to the double
/// ring) should lie between them, so it fills at least half of the shorter
/// image side without being cut off.
class BoardTemplatePainter extends CustomPainter {
  /// Creates the painter.
  const BoardTemplatePainter({required this.color});

  /// Line colour.
  final Color color;

  /// Diameter of the inner circle relative to the shorter side.
  static const inner = 0.5;

  /// Diameter of the outer circle relative to the shorter side.
  static const outer = 0.92;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final side = math.min(size.width, size.height);
    final shade = Paint()..color = const Color(0x33000000);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    // Darken outside the outer circle.
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addOval(Rect.fromCircle(center: c, radius: side * outer / 2)),
      shade,
    );
    canvas
      ..drawCircle(c, side * outer / 2, line)
      ..drawCircle(c, side * inner / 2, line..strokeWidth = 1.5);
    // Cross-hair in the centre.
    const arm = 10.0;
    canvas
      ..drawLine(c - const Offset(arm, 0), c + const Offset(arm, 0), line)
      ..drawLine(c - const Offset(0, arm), c + const Offset(0, arm), line);
  }

  @override
  bool shouldRepaint(BoardTemplatePainter oldDelegate) =>
      oldDelegate.color != color;
}
