import 'dart:math' as math;

/// A point on the board surface in millimetres.
///
/// Coordinate system: origin at the centre of the bull, x to the right,
/// y upwards, as seen from the front with the 20 at the top. Note that image
/// coordinates have y pointing down; the calibration homography maps image
/// pixels directly into this system, so no other code needs to flip axes.
class BoardPoint {
  /// Creates a point from cartesian coordinates in millimetres.
  const BoardPoint(this.x, this.y);

  /// Creates a point from polar coordinates.
  ///
  /// [angleDegrees] is measured clockwise from 12 o'clock, so the point is
  /// `(r·sin θ, r·cos θ)`.
  factory BoardPoint.polar(double radius, double angleDegrees) {
    final rad = angleDegrees * math.pi / 180;
    return BoardPoint(radius * math.sin(rad), radius * math.cos(rad));
  }

  /// The centre of the bull.
  static const BoardPoint origin = BoardPoint(0, 0);

  /// Horizontal coordinate in mm (positive to the right).
  final double x;

  /// Vertical coordinate in mm (positive upwards).
  final double y;

  /// Distance from the centre in mm.
  double get radius => math.sqrt(x * x + y * y);

  /// Angle in degrees, clockwise from 12 o'clock, normalised to [0, 360).
  ///
  /// `atan2(x, y)` (arguments swapped compared to the usual maths convention)
  /// measures the angle from the positive y-axis towards the positive x-axis,
  /// i.e. clockwise from the top.
  double get angleDegrees {
    var a = math.atan2(x, y) * 180 / math.pi;
    if (a < 0) a += 360;
    if (a >= 360) a -= 360;
    return a;
  }

  /// Euclidean distance to [other] in mm.
  double distanceTo(BoardPoint other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  @override
  bool operator ==(Object other) =>
      other is BoardPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() =>
      'BoardPoint(${x.toStringAsFixed(2)}, ${y.toStringAsFixed(2)})';
}
