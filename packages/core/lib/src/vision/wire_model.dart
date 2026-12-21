import '../board/board_point.dart';
import '../board/board_spec.dart';
import 'calibration.dart';
import 'image_point.dart';

/// The wires of the board (rings and segment lines) projected into the
/// camera image, to check a calibration by eye.
class WireModel {
  /// Creates a wire model from its parts.
  const WireModel({
    required this.rings,
    required this.spokes,
    required this.labels,
  });

  /// Projects the board of [spec] with [calibration].
  ///
  /// Rings are sampled every [stepDegrees]; parts behind the camera are
  /// left out.
  factory WireModel.of(
    Calibration calibration, {
    BoardSpec spec = BoardSpec.standard,
    double stepDegrees = 3,
  }) {
    final g = calibration.boardToImage;
    ImagePoint? project(BoardPoint p) => g.toImage(p);

    final rings = <List<ImagePoint>>[];
    for (final r in spec.ringRadii) {
      final ring = <ImagePoint>[];
      for (var a = 0.0; a <= 360; a += stepDegrees) {
        final p = project(BoardPoint.polar(r, a));
        if (p != null) ring.add(p);
      }
      rings.add(ring);
    }
    final spokes = <(ImagePoint, ImagePoint)>[];
    for (var i = 0; i < BoardSpec.segmentOrder.length; i++) {
      final a = BoardSpec.segmentAngle / 2 + i * BoardSpec.segmentAngle;
      final from = project(BoardPoint.polar(spec.outerBullRadius, a));
      final to = project(BoardPoint.polar(spec.doubleOuterRadius, a));
      if (from != null && to != null) spokes.add((from, to));
    }
    final labels = <int, ImagePoint>{};
    for (var i = 0; i < BoardSpec.segmentOrder.length; i++) {
      final p = project(
        BoardPoint.polar(
          spec.doubleOuterRadius + 18,
          i * BoardSpec.segmentAngle,
        ),
      );
      if (p != null) labels[BoardSpec.segmentOrder[i]] = p;
    }
    return WireModel(rings: rings, spokes: spokes, labels: labels);
  }

  /// One polyline per ring, from the bull outwards.
  final List<List<ImagePoint>> rings;

  /// The 20 segment boundaries from the outer bull to the double ring.
  final List<(ImagePoint, ImagePoint)> spokes;

  /// Where the segment numbers sit (just outside the double ring).
  final Map<int, ImagePoint> labels;
}
