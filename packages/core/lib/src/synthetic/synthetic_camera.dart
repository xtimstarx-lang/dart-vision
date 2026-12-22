import 'dart:math' as math;

import '../board/board_point.dart';
import '../vision/homography.dart';
import '../vision/image_point.dart';

/// A SYNTHETIC pinhole camera looking at the board, for tests.
///
/// Board coordinates: X right, Y up, Z out of the board towards the
/// thrower (mm). Camera coordinates follow the usual convention: x right,
/// y down, z forward. The board→image homography is G = K·[r1 r2 t].
class SyntheticCamera {
  /// A camera at [position] (board coordinates, mm) looking at [target].
  SyntheticCamera({
    required List<double> position,
    List<double> target = const [0, 0, 0],
    this.width = 1280,
    this.height = 720,
    double hFovDegrees = 65,
  }) : focal = (width / 2) / math.tan(hFovDegrees * math.pi / 360) {
    final f = _normalise(_sub(target, position));
    final x = _normalise(_cross(f, const [0, 1, 0]));
    final y = _cross(f, x);
    rotation = [x, y, f];
    translation = [for (final row in rotation) -_dot(row, position)];
  }

  /// A camera placed like the setup guide says: [distance] mm from the bull,
  /// [angleDegrees] between the line of sight and the board normal, coming
  /// from below-right by [sideDegrees] around the board normal.
  factory SyntheticCamera.placed({
    double distance = 700,
    double angleDegrees = 45,
    double sideDegrees = 200,
    int width = 1280,
    int height = 720,
  }) {
    final a = angleDegrees * math.pi / 180;
    final s = sideDegrees * math.pi / 180;
    final r = distance * math.sin(a);
    return SyntheticCamera(
      position: [r * math.sin(s), r * math.cos(s), distance * math.cos(a)],
      width: width,
      height: height,
    );
  }

  /// Image width in pixels.
  final int width;

  /// Image height in pixels.
  final int height;

  /// Focal length in pixels.
  final double focal;

  /// Rows: the camera's x, y and viewing axis in board coordinates.
  late final List<List<double>> rotation;

  /// Board origin in camera coordinates (mm).
  late final List<double> translation;

  /// Projects a 3D board point (Z = 0 is the board surface).
  ImagePoint project(double x, double y, [double z = 0]) {
    final c = [
      for (var i = 0; i < 3; i++)
        rotation[i][0] * x +
            rotation[i][1] * y +
            rotation[i][2] * z +
            translation[i],
    ];
    return ImagePoint(
      focal * c[0] / c[2] + width / 2,
      focal * c[1] / c[2] + height / 2,
    );
  }

  /// Image position of a board point.
  ImagePoint imageOf(BoardPoint p) => project(p.x, p.y);

  /// The exact board→image homography G = K·[r1 r2 t].
  Homography get boardToImage {
    final k = [focal, 0.0, width / 2, 0.0, focal, height / 2, 0.0, 0.0, 1.0];
    final rt = [
      for (var i = 0; i < 3; i++) ...[
        rotation[i][0],
        rotation[i][1],
        translation[i],
      ],
    ];
    return (Homography(k) * Homography(rt)).normalised();
  }

  static List<double> _sub(List<double> a, List<double> b) => [
    a[0] - b[0],
    a[1] - b[1],
    a[2] - b[2],
  ];
  static double _dot(List<double> a, List<double> b) =>
      a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
  static List<double> _cross(List<double> a, List<double> b) => [
    a[1] * b[2] - a[2] * b[1],
    a[2] * b[0] - a[0] * b[2],
    a[0] * b[1] - a[1] * b[0],
  ];
  static List<double> _normalise(List<double> v) {
    final l = math.sqrt(_dot(v, v));
    return [v[0] / l, v[1] / l, v[2] / l];
  }
}
