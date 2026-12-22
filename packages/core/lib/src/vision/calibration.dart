import 'dart:math' as math;

import '../board/board_point.dart';
import '../board/board_spec.dart';
import 'camera_anchors.dart';
import 'gray_frame.dart';
import 'homography.dart';
import 'image_point.dart';

/// The points the user taps during calibration.
///
/// K1–K4 lie on the outer edge of the double ring at segment boundaries,
/// 90° apart (clockwise from 12 o'clock); the optional fifth point is the
/// centre of the bull.
abstract final class CalibrationTargets {
  /// Angle θ of K1–K4 (boundaries 20/1, 6/10, 3/19, 11/14).
  static const angles = [9.0, 99.0, 189.0, 279.0];

  /// The segments on either side of each rim point, for the instructions.
  static const boundaries = [(20, 1), (6, 10), (3, 19), (11, 14)];

  /// Board coordinates of K1–K4: (170·sin θ, 170·cos θ).
  static List<BoardPoint> rimPoints([BoardSpec spec = BoardSpec.standard]) => [
    for (final a in angles) BoardPoint.polar(spec.doubleOuterRadius, a),
  ];

  /// Board coordinates of the bull centre.
  static const bull = BoardPoint.origin;
}

/// Problems found when checking the tapped points.
enum CalibrationIssue {
  /// Fewer than 4 points.
  tooFewPoints,

  /// Three of the four rim points (almost) on one line.
  collinear,

  /// K1–K4 are not in clockwise order (wrong points or mixed up).
  notClockwise,

  /// The points do not define a valid perspective mapping.
  degenerate,

  /// Part of the board would lie outside the camera image.
  boardOutsideImage,
}

/// Outcome of [Calibration.compute]: either a calibration or the issues.
class CalibrationResult {
  /// Creates a result.
  const CalibrationResult({this.calibration, this.issues = const []});

  /// The calibration if the points passed all checks.
  final Calibration? calibration;

  /// What is wrong with the points (empty on success).
  final List<CalibrationIssue> issues;

  /// Whether a calibration was computed.
  bool get isValid => calibration != null;
}

/// The link between camera image and board: which pixel shows which
/// board position.
class Calibration {
  /// Creates a calibration; usually via [compute] or [fromJson].
  Calibration({
    required this.imageToBoard,
    required this.imageWidth,
    required this.imageHeight,
    required this.points,
    required this.createdAt,
    this.bullErrorMm,
    this.anchors,
  }) : boardToImage = imageToBoard.inverse();

  /// Restores a calibration from [toJson].
  factory Calibration.fromJson(Map<String, Object?> json) => Calibration(
    imageToBoard: Homography.fromJson(json['imageToBoard']! as List<Object?>),
    imageWidth: (json['imageWidth']! as num).toInt(),
    imageHeight: (json['imageHeight']! as num).toInt(),
    points: [
      for (final p in json['points']! as List<Object?>)
        ImagePoint.fromJson(p! as List<Object?>),
    ],
    createdAt: DateTime.parse(json['createdAt']! as String),
    bullErrorMm: (json['bullErrorMm'] as num?)?.toDouble(),
    anchors: json['anchors'] == null
        ? null
        : CameraAnchors.fromJson(json['anchors']! as Map<String, Object?>),
  );

  /// Error from which the bull check is shown as a warning.
  static const warnBullErrorMm = 3.0;

  /// Radius of the area in which motion counts: the whole board including
  /// the number ring (Ø 451 mm), so a dart is seen as it arrives.
  static const motionRegionRadiusMm = 225.0;

  /// H: image pixel → board millimetres.
  final Homography imageToBoard;

  /// G = H⁻¹: board millimetres → image pixel.
  final Homography boardToImage;

  /// Width of the camera image the points were tapped on.
  final int imageWidth;

  /// Height of that image.
  final int imageHeight;

  /// The tapped points: K1–K4, optionally the bull as fifth.
  final List<ImagePoint> points;

  /// When the calibration was made.
  final DateTime createdAt;

  /// With a tapped bull: distance in mm between the tapped bull and where
  /// the four rim points put it. A check of how exactly the points were
  /// placed; `null` without a fifth point.
  final double? bullErrorMm;

  /// Pictures of the calibration points, to notice later that the phone was
  /// moved; `null` for calibrations saved before milestone 6.
  final CameraAnchors? anchors;

  /// Whether [bullErrorMm] is large enough to warn about.
  bool get hasBullWarning => (bullErrorMm ?? 0) >= warnBullErrorMm;

  /// The same calibration with [anchors] cut out of [frame], the picture
  /// the points were tapped on.
  Calibration withAnchors(GrayFrame frame) => Calibration(
    imageToBoard: imageToBoard,
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    points: points,
    createdAt: createdAt,
    bullErrorMm: bullErrorMm,
    anchors: CameraAnchors.fromFrame(frame, points),
  );

  /// Whether this calibration fits frames of the given size.
  bool matchesImage(int width, int height) =>
      width == imageWidth && height == imageHeight;

  /// JSON representation.
  Map<String, Object?> toJson() => {
    'version': 1,
    'imageToBoard': imageToBoard.toJson(),
    'imageWidth': imageWidth,
    'imageHeight': imageHeight,
    'points': [for (final p in points) p.toJson()],
    'createdAt': createdAt.toIso8601String(),
    'bullErrorMm': bullErrorMm,
    if (anchors != null) 'anchors': anchors!.toJson(),
  };

  /// Checks the tapped [points] (K1–K4 and optionally the bull) on an image
  /// of [imageWidth] × [imageHeight] pixels and computes the calibration.
  ///
  /// Checks: four rim points, no three on a line, clockwise order, a valid
  /// homography, and the whole board inside the image. With a fifth point
  /// the homography is fitted to all five (least squares) and the bull
  /// check ([bullErrorMm]) uses the four rim points alone.
  static CalibrationResult compute(
    List<ImagePoint> points, {
    required int imageWidth,
    required int imageHeight,
    BoardSpec spec = BoardSpec.standard,
    DateTime? now,
  }) {
    if (points.length < 4) {
      return const CalibrationResult(issues: [CalibrationIssue.tooFewPoints]);
    }
    final rim = points.sublist(0, 4);
    final issues = <CalibrationIssue>[];
    if (_hasCollinearTriple(rim)) issues.add(CalibrationIssue.collinear);
    if (_signedArea(rim) <= 0) issues.add(CalibrationIssue.notClockwise);
    if (issues.isNotEmpty) return CalibrationResult(issues: issues);

    final rimBoard = CalibrationTargets.rimPoints(spec);
    final Homography h;
    double? bullError;
    try {
      final h4 = Homography.imageToBoard(rim, rimBoard);
      if (points.length >= 5) {
        bullError = h4.toBoard(points[4])?.radius;
        h = Homography.imageToBoard(points.sublist(0, 5), [
          ...rimBoard,
          CalibrationTargets.bull,
        ]);
      } else {
        h = h4;
      }
      if (h.determinant.abs() < 1e-15) {
        return const CalibrationResult(issues: [CalibrationIssue.degenerate]);
      }
    } on DegenerateHomographyException {
      return const CalibrationResult(issues: [CalibrationIssue.degenerate]);
    }

    final calibration = Calibration(
      imageToBoard: h,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      points: List.unmodifiable(points.take(5)),
      createdAt: now ?? DateTime.now(),
      bullErrorMm: bullError,
    );
    if (!calibration._boardInsideImage(spec)) {
      return const CalibrationResult(
        issues: [CalibrationIssue.boardOutsideImage],
      );
    }
    return CalibrationResult(calibration: calibration);
  }

  /// Outline of the board (circle of [radius] mm) in image pixels, or
  /// `null` if part of it would lie behind the camera.
  List<ImagePoint>? outline(double radius, {int steps = 72}) {
    final result = <ImagePoint>[];
    // All board points must lie on the same side of the camera as the
    // board centre (same sign of w), otherwise the circle is not visible.
    final w0 = boardToImage.wOf(0, 0);
    for (var i = 0; i < steps; i++) {
      final p = BoardPoint.polar(radius, i * 360 / steps);
      if (boardToImage.wOf(p.x, p.y) * w0 <= 0) return null;
      final q = boardToImage.toImage(p);
      if (q == null) return null;
      result.add(q);
    }
    return result;
  }

  bool _boardInsideImage(BoardSpec spec) {
    final o = outline(spec.doubleOuterRadius);
    if (o == null) return false;
    return o.every(
      (p) => p.x >= 0 && p.y >= 0 && p.x <= imageWidth && p.y <= imageHeight,
    );
  }

  /// Twice the signed polygon area in image coordinates (y down): positive
  /// when the points run clockwise on screen.
  static double _signedArea(List<ImagePoint> p) {
    var s = 0.0;
    for (var i = 0; i < p.length; i++) {
      final a = p[i];
      final b = p[(i + 1) % p.length];
      s += a.x * b.y - b.x * a.y;
    }
    return s;
  }

  static bool _hasCollinearTriple(List<ImagePoint> p) {
    var maxD = 0.0;
    for (final a in p) {
      for (final b in p) {
        maxD = math.max(maxD, a.distanceTo(b));
      }
    }
    if (maxD < 1) return true;
    for (var i = 0; i < p.length; i++) {
      for (var j = i + 1; j < p.length; j++) {
        for (var k = j + 1; k < p.length; k++) {
          final area =
              ((p[j].x - p[i].x) * (p[k].y - p[i].y) -
                      (p[k].x - p[i].x) * (p[j].y - p[i].y))
                  .abs() /
              2;
          // A triangle thinner than 2 % of the point spread squared.
          if (area < 0.02 * maxD * maxD) return true;
        }
      }
    }
    return false;
  }
}
