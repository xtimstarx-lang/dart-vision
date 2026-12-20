import 'dart:math' as math;
import 'dart:ui';

import 'package:dart_vision_core/dart_vision_core.dart';

/// Converts between board millimetres and widget pixels for a board drawn
/// centred in a square area.
///
/// Board coordinates have y pointing up, canvas coordinates y pointing down,
/// so the y-axis is flipped here and nowhere else in the drawing code.
class BoardCanvasMapping {
  /// Creates a mapping for a widget of [size] that shows the board up to
  /// [displayRadiusMm] (the number ring included).
  BoardCanvasMapping(this.size, {this.displayRadiusMm = defaultDisplayRadius})
    : center = Offset(size.width / 2, size.height / 2),
      scale = size.shortestSide / 2 / displayRadiusMm;

  /// Radius shown by default: the whole board including the number ring.
  static const double defaultDisplayRadius = 225;

  /// Widget size in logical pixels.
  final Size size;

  /// Largest board radius (mm) that is visible.
  final double displayRadiusMm;

  /// Board centre in widget pixels.
  final Offset center;

  /// Pixels per millimetre.
  final double scale;

  /// Board point (mm) → widget pixels.
  Offset toCanvas(BoardPoint p) =>
      Offset(center.dx + p.x * scale, center.dy - p.y * scale);

  /// Widget pixels → board point (mm).
  BoardPoint toBoard(Offset o) =>
      BoardPoint((o.dx - center.dx) / scale, (center.dy - o.dy) / scale);

  /// Board angle (degrees clockwise from 12 o'clock) → canvas arc angle
  /// (radians clockwise from 3 o'clock, as used by [Canvas.drawArc]).
  static double canvasAngle(double boardDegrees) =>
      (boardDegrees - 90) * math.pi / 180;

  /// Circle of [radiusMm] around the board centre, in widget pixels.
  Rect circleRect(double radiusMm) =>
      Rect.fromCircle(center: center, radius: radiusMm * scale);
}
