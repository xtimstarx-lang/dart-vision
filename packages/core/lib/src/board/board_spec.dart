/// Geometry of a steel-tip dartboard.
///
/// All radii are measured in millimetres from the centre of the bull. Wire
/// thickness is ignored: a point lies in exactly one region (see
/// [Dartboard.hitAt] for the boundary convention).
class BoardSpec {
  /// Creates a board specification. Radii must be strictly increasing.
  const BoardSpec({
    required this.innerBullRadius,
    required this.outerBullRadius,
    required this.tripleInnerRadius,
    required this.tripleOuterRadius,
    required this.doubleInnerRadius,
    required this.doubleOuterRadius,
  }) : assert(
         0 < innerBullRadius &&
             innerBullRadius < outerBullRadius &&
             outerBullRadius < tripleInnerRadius &&
             tripleInnerRadius < tripleOuterRadius &&
             tripleOuterRadius < doubleInnerRadius &&
             doubleInnerRadius < doubleOuterRadius,
         'Board radii must be strictly increasing',
       );

  /// Standard tournament board (WDF/PDC dimensions).
  static const BoardSpec standard = BoardSpec(
    innerBullRadius: 6.35,
    outerBullRadius: 15.9,
    tripleInnerRadius: 99,
    tripleOuterRadius: 107,
    doubleInnerRadius: 162,
    doubleOuterRadius: 170,
  );

  /// Segment numbers in clockwise order, starting with the 20 at the top.
  static const List<int> segmentOrder = [
    20, 1, 18, 4, 13, 6, 10, 15, 2, 17, //
    3, 19, 7, 16, 8, 11, 14, 9, 12, 5,
  ];

  /// Angular width of one segment in degrees (360 / 20).
  static const double segmentAngle = 18;

  /// Radius of the inner bull (50 points, counts as a double).
  final double innerBullRadius;

  /// Radius of the outer bull (25 points).
  final double outerBullRadius;

  /// Inner edge of the triple ring.
  final double tripleInnerRadius;

  /// Outer edge of the triple ring.
  final double tripleOuterRadius;

  /// Inner edge of the double ring.
  final double doubleInnerRadius;

  /// Outer edge of the double ring; everything beyond scores nothing.
  final double doubleOuterRadius;

  /// All ring radii from the inside out, e.g. for drawing wires.
  List<double> get ringRadii => [
    innerBullRadius,
    outerBullRadius,
    tripleInnerRadius,
    tripleOuterRadius,
    doubleInnerRadius,
    doubleOuterRadius,
  ];
}
