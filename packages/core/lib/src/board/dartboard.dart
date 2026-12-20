import 'dart:math' as math;

import 'board_point.dart';
import 'board_spec.dart';
import 'dart_field.dart';

/// Geometric region of the board a point falls into.
///
/// Finer than [DartField]: the inner and outer single areas of a segment are
/// different regions but the same field.
enum BoardRegion {
  /// Inner bull (50).
  bull,

  /// Outer bull (25).
  outerBull,

  /// Single area between the outer bull and the triple ring.
  innerSingle,

  /// Triple ring.
  tripleRing,

  /// Single area between the triple ring and the double ring.
  outerSingle,

  /// Double ring.
  doubleRing,

  /// Outside the double ring.
  miss,
}

/// Result of locating a point on the board.
class BoardHit {
  /// Creates a hit result.
  const BoardHit({
    required this.point,
    required this.field,
    required this.region,
    required this.segment,
  });

  /// The point that was looked up, in board millimetres.
  final BoardPoint point;

  /// The scoring field.
  final DartField field;

  /// The geometric region.
  final BoardRegion region;

  /// Segment number 1–20 under the point. Also set for bulls and misses
  /// (the segment in whose angular range the point lies), which is useful
  /// for statistics and drawing.
  final int segment;

  @override
  String toString() => 'BoardHit($field, $region, $point)';
}

/// Maps points on the board to scores and back.
///
/// Boundary convention (wires are treated as infinitely thin):
///
/// ```text
/// r ≤ innerBull                    → Bull (50)
/// r ≤ outerBull                    → Outer bull (25)
/// r > doubleOuter                  → Miss
/// tripleInner ≤ r ≤ tripleOuter    → Triple
/// doubleInner ≤ r ≤ doubleOuter    → Double
/// otherwise                        → Single
/// segment = order[floor(((θ + 9) mod 360) / 18)]
/// ```
class Dartboard {
  /// Creates a board with the given geometry.
  const Dartboard([this.spec = BoardSpec.standard]);

  /// The board geometry.
  final BoardSpec spec;

  /// Segment number (1–20) for an angle in degrees, clockwise from the top.
  ///
  /// The 20 is centred at 0°, so it covers [−9°, 9°). Shifting by half a
  /// segment (9°) and dividing by the segment width (18°) gives the index into
  /// [BoardSpec.segmentOrder].
  int segmentAt(double angleDegrees) {
    const half = BoardSpec.segmentAngle / 2;
    var shifted = (angleDegrees + half) % 360;
    if (shifted < 0) shifted += 360;
    final index = (shifted / BoardSpec.segmentAngle).floor() % 20;
    return BoardSpec.segmentOrder[index];
  }

  /// Centre angle (degrees, clockwise from top) of [segment] (1–20).
  double segmentCenterAngle(int segment) {
    final index = BoardSpec.segmentOrder.indexOf(segment);
    if (index < 0) {
      throw ArgumentError.value(segment, 'segment', 'must be 1–20');
    }
    return index * BoardSpec.segmentAngle;
  }

  /// Region of the board at radius [r] (mm), independent of the angle.
  BoardRegion regionAtRadius(double r) {
    if (r <= spec.innerBullRadius) return BoardRegion.bull;
    if (r <= spec.outerBullRadius) return BoardRegion.outerBull;
    if (r > spec.doubleOuterRadius) return BoardRegion.miss;
    if (r >= spec.doubleInnerRadius) return BoardRegion.doubleRing;
    if (r > spec.tripleOuterRadius) return BoardRegion.outerSingle;
    if (r >= spec.tripleInnerRadius) return BoardRegion.tripleRing;
    return BoardRegion.innerSingle;
  }

  /// Locates [point] on the board.
  BoardHit hitAt(BoardPoint point) {
    final region = regionAtRadius(point.radius);
    final segment = segmentAt(point.angleDegrees);
    final field = switch (region) {
      BoardRegion.bull => DartField.bull,
      BoardRegion.outerBull => DartField.outerBull,
      BoardRegion.miss => DartField.miss,
      BoardRegion.tripleRing => TripleField(segment),
      BoardRegion.doubleRing => DoubleField(segment),
      BoardRegion.innerSingle ||
      BoardRegion.outerSingle => SingleField(segment),
    };
    return BoardHit(
      point: point,
      field: field,
      region: region,
      segment: segment,
    );
  }

  /// Scoring field at [point].
  DartField fieldAt(BoardPoint point) => hitAt(point).field;

  /// Middle radius of [region] (mm). For [BoardRegion.miss] a point just
  /// outside the double ring is returned.
  double regionCenterRadius(BoardRegion region) => switch (region) {
    BoardRegion.bull => 0,
    BoardRegion.outerBull => (spec.innerBullRadius + spec.outerBullRadius) / 2,
    BoardRegion.innerSingle =>
      (spec.outerBullRadius + spec.tripleInnerRadius) / 2,
    BoardRegion.tripleRing =>
      (spec.tripleInnerRadius + spec.tripleOuterRadius) / 2,
    BoardRegion.outerSingle =>
      (spec.tripleOuterRadius + spec.doubleInnerRadius) / 2,
    BoardRegion.doubleRing =>
      (spec.doubleInnerRadius + spec.doubleOuterRadius) / 2,
    BoardRegion.miss => spec.doubleOuterRadius + 20,
  };

  /// Centre of [region] within [segment] (1–20).
  BoardPoint regionCenter(int segment, BoardRegion region) {
    if (region == BoardRegion.bull) return BoardPoint.origin;
    return BoardPoint.polar(
      regionCenterRadius(region),
      segmentCenterAngle(segment),
    );
  }

  /// A representative aiming point for [field].
  ///
  /// Singles use the outer single area (it is the larger one); the outer bull
  /// and misses use the direction of the 20.
  BoardPoint centerOf(DartField field) => switch (field) {
    BullField() => BoardPoint.origin,
    OuterBullField() => regionCenter(20, BoardRegion.outerBull),
    MissField() => regionCenter(20, BoardRegion.miss),
    SingleField(:final number) => regionCenter(number, BoardRegion.outerSingle),
    DoubleField(:final number) => regionCenter(number, BoardRegion.doubleRing),
    TripleField(:final number) => regionCenter(number, BoardRegion.tripleRing),
  };

  /// Distance in mm from [point] to the nearest wire (ring or segment
  /// boundary) that would change the score.
  ///
  /// Used later as a confidence signal: a detected tip 0.5 mm from a wire is
  /// much less certain than one in the middle of a field. Segment wires are
  /// ignored inside the bulls, where the segment does not matter.
  double distanceToNearestBoundary(BoardPoint point) {
    final r = point.radius;
    var best = double.infinity;
    for (final ring in spec.ringRadii) {
      best = math.min(best, (r - ring).abs());
    }
    if (r > spec.outerBullRadius && r <= spec.doubleOuterRadius) {
      // Angular offset to the nearest segment boundary (at 9° + k·18°).
      const half = BoardSpec.segmentAngle / 2;
      final within = (point.angleDegrees + half) % BoardSpec.segmentAngle;
      final dAngle = math.min(within, BoardSpec.segmentAngle - within);
      // Perpendicular distance from the point to the radial wire line.
      best = math.min(best, r * math.sin(dAngle * math.pi / 180));
    }
    return best;
  }
}
