import 'dart:math' as math;

import '../board/board_point.dart';
import 'homography.dart';
import 'image_point.dart';

/// Pinhole camera whose pose is recovered from the board homography.
///
/// The homography alone describes points *on* the board. A dart sticks out
/// of it, so to know in which image direction it points, the third axis is
/// needed as well. With a rough guess of the focal length that axis follows
/// from the homography (spec section 6.4):
///
/// * `K = [f 0 cx; 0 f cy; 0 0 1]` with `f = (width / 2) / tan(hFOV / 2)`
/// * `K⁻¹ · G = λ · [r1 r2 t]`, `λ = 1 / ‖K⁻¹ · g1‖`
/// * `r3 = r1 × r2`, with the sign of λ chosen so that the camera centre
///   `C = −Rᵀ · t` lies in front of the board (`C_z > 0`), on the side the
///   darts stick out.
class CameraModel {
  CameraModel._({
    required this.focal,
    required this.width,
    required this.height,
    required this._r1,
    required this._r2,
    required this._r3,
    required this._t,
  });

  /// Recovers the pose from [boardToImage] (G) for images of
  /// [width] × [height] pixels. [hFovDegrees] is the field of view along
  /// the longer side: "horizontal" with the phone held in landscape, also
  /// when the frames arrive in portrait (iOS).
  factory CameraModel.fromHomography(
    Homography boardToImage, {
    required int width,
    required int height,
    double hFovDegrees = defaultHFovDegrees,
  }) {
    final f =
        (math.max(width, height) / 2) / math.tan(hFovDegrees * math.pi / 360);
    final g = boardToImage.m;
    // K⁻¹ · (u, v, w) = ((u − cx·w) / f, (v − cy·w) / f, w)
    List<double> unproject(int col) {
      final w = g[6 + col];
      return [
        (g[col] - width / 2 * w) / f,
        (g[3 + col] - height / 2 * w) / f,
        w,
      ];
    }

    final a1 = unproject(0);
    final a2 = unproject(1);
    final a3 = unproject(2);
    final n1 = _norm(a1);
    if (n1 < 1e-12) {
      throw const DegenerateHomographyException('No camera pose');
    }
    // In front of the camera the board centre has depth t_z > 0; G is only
    // known up to its sign, so pick the sign of λ accordingly.
    final lambda = (a3[2] < 0 ? -1 : 1) / n1;
    final r1 = _scale(a1, lambda);
    var r2 = _scale(a2, lambda);
    final t = _scale(a3, lambda);
    // With a wrong focal length r1 and r2 are not exactly orthonormal; make
    // them so (Gram–Schmidt), keeping r1.
    r2 = _sub(r2, _scale(r1, _dot(r1, r2)));
    r2 = _scale(r2, 1 / _norm(r2));
    var r3 = _cross(r1, r2);
    // C_z = −r3 · t must be positive.
    if (_dot(r3, t) > 0) r3 = _scale(r3, -1);
    return CameraModel._(
      focal: f,
      width: width,
      height: height,
      r1: r1,
      r2: r2,
      r3: r3,
      t: t,
    );
  }

  /// Typical horizontal field of view of a phone's main camera in landscape
  /// video. Adjustable in the settings.
  static const defaultHFovDegrees = 65.0;

  /// Focal length in pixels.
  final double focal;

  /// Image width in pixels.
  final int width;

  /// Image height in pixels.
  final int height;

  final List<double> _r1;
  final List<double> _r2;
  final List<double> _r3;
  final List<double> _t;

  /// Camera centre in board coordinates (mm): x right, y up, z out of the
  /// board towards the thrower.
  (double, double, double) get cameraCentre =>
      (-_dot(_r1, _t), -_dot(_r2, _t), -_dot(_r3, _t));

  /// Angle in degrees between the line of sight to the bull and the board's
  /// normal (0° = straight on).
  double get viewAngleDegrees {
    final (x, y, z) = cameraCentre;
    return math.atan2(math.sqrt(x * x + y * y), z) * 180 / math.pi;
  }

  /// Projects a point [z] mm in front of the board position ([x], [y]).
  /// Returns `null` for points behind the camera.
  ImagePoint? project(double x, double y, [double z = 0]) {
    final p = [
      for (var i = 0; i < 3; i++) x * _r1[i] + y * _r2[i] + z * _r3[i] + _t[i],
    ];
    if (p[2] <= 1e-9) return null;
    return ImagePoint(
      focal * p[0] / p[2] + width / 2,
      focal * p[1] / p[2] + height / 2,
    );
  }

  /// Image vector from the board surface at [p] to the point [heightMm] in
  /// front of it: the direction in which a dart sticking straight in at [p]
  /// points away from its tip, d(P) in the spec. The length is in pixels.
  ({double x, double y}) dartVector(BoardPoint p, {double heightMm = 20}) {
    final a = project(p.x, p.y);
    final b = project(p.x, p.y, heightMm);
    if (a == null || b == null) return (x: 0, y: 0);
    return (x: b.x - a.x, y: b.y - a.y);
  }

  /// Image pixels per millimetre at the board position [p] for lengths
  /// across the line of sight: focal length ÷ depth.
  double pixelsPerMm(BoardPoint p) {
    final z = p.x * _r1[2] + p.y * _r2[2] + _t[2];
    return z <= 1e-9 ? 0 : focal / z;
  }

  static double _dot(List<double> a, List<double> b) =>
      a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
  static double _norm(List<double> a) => math.sqrt(_dot(a, a));
  static List<double> _scale(List<double> a, double s) => [
    a[0] * s,
    a[1] * s,
    a[2] * s,
  ];
  static List<double> _sub(List<double> a, List<double> b) => [
    a[0] - b[0],
    a[1] - b[1],
    a[2] - b[2],
  ];
  static List<double> _cross(List<double> a, List<double> b) => [
    a[1] * b[2] - a[2] * b[1],
    a[2] * b[0] - a[0] * b[2],
    a[0] * b[1] - a[1] * b[0],
  ];
}
