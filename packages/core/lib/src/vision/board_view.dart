import 'dart:math' as math;
import 'dart:typed_data';

import '../board/board_point.dart';
import '../recording/crop_rect.dart';
import 'calibration.dart';
import 'camera_model.dart';
import 'gray_frame.dart';
import 'image_ops.dart';
import 'image_point.dart';

/// The part of the camera picture the dart detection works on, with the
/// geometry needed there: the board seen by the calibrated camera plus the
/// space in front of it into which darts stick.
class BoardView {
  BoardView._({
    required this.calibration,
    required this.camera,
    required this.crop,
    required this.mask,
    required this.maskCount,
  });

  /// Works out the view for [calibration] and the camera's field of view.
  /// If only a part of the frame is known (a stored picture), [within]
  /// names that part.
  factory BoardView(
    Calibration calibration, {
    double hFovDegrees = CameraModel.defaultHFovDegrees,
    CropRect? within,
  }) {
    final camera = CameraModel.fromHomography(
      calibration.boardToImage,
      width: calibration.imageWidth,
      height: calibration.imageHeight,
      hFovDegrees: hFovDegrees,
    );
    // Convex hull of the board outline and the same circle at dart length
    // in front of the board: every dart in the board lies inside.
    final points = <ImagePoint>[];
    for (var a = 0; a < 360; a += 5) {
      final b = BoardPoint.polar(
        Calibration.motionRegionRadiusMm,
        a.toDouble(),
      );
      for (final z in const [0.0, dartReachMm]) {
        final p = camera.project(b.x, b.y, z);
        if (p != null) points.add(p);
      }
    }
    final hull = convexHull(points);
    var x0 = calibration.imageWidth;
    var y0 = calibration.imageHeight;
    var x1 = 0;
    var y1 = 0;
    for (final p in hull) {
      x0 = math.min(x0, p.x.floor() - 2);
      y0 = math.min(y0, p.y.floor() - 2);
      x1 = math.max(x1, p.x.ceil() + 2);
      y1 = math.max(y1, p.y.ceil() + 2);
    }
    final limit =
        within ??
        CropRect.full(calibration.imageWidth, calibration.imageHeight);
    x0 = math.max(limit.x, x0);
    y0 = math.max(limit.y, y0);
    x1 = math.min(limit.x + limit.width, x1);
    y1 = math.min(limit.y + limit.height, y1);
    final crop = CropRect(x0, y0, x1 - x0, y1 - y0);
    final mask = polygonMask(crop.width, crop.height, [
      for (final p in hull) ImagePoint(p.x - x0, p.y - y0),
    ]);
    var count = 0;
    for (final v in mask) {
      count += v;
    }
    return BoardView._(
      calibration: calibration,
      camera: camera,
      crop: crop,
      mask: mask,
      maskCount: count,
    );
  }

  /// How far in front of the board a dart reaches.
  static const dartReachMm = 150.0;

  /// The calibration behind this view.
  final Calibration calibration;

  /// The camera's pose.
  final CameraModel camera;

  /// Part of the frame that is analysed. All detection images have this
  /// size; add `crop.x`/`crop.y` to get frame pixels.
  final CropRect crop;

  /// 1 where the board or a dart in it can be seen, 0 elsewhere.
  final Uint8List mask;

  /// Number of 1s in [mask].
  final int maskCount;

  /// Board position of the bull.
  BoardPoint get boardCentre => BoardPoint.origin;

  /// Copies the analysed part out of a whole [frame].
  GrayFrame cropOf(GrayFrame frame) {
    if (!calibration.matchesImage(frame.width, frame.height)) {
      throw ArgumentError(
        'Frame ${frame.width}x${frame.height} does not fit the calibration '
        '(${calibration.imageWidth}x${calibration.imageHeight})',
      );
    }
    final out = Uint8List(crop.width * crop.height);
    for (var y = 0; y < crop.height; y++) {
      final from = (crop.y + y) * frame.stride + crop.x;
      out.setRange(y * crop.width, (y + 1) * crop.width, frame.bytes, from);
    }
    return GrayFrame(
      width: crop.width,
      height: crop.height,
      bytes: out,
      timestampMicros: frame.timestampMicros,
    );
  }

  /// Board position under the crop pixel ([x], [y]).
  BoardPoint? boardAt(double x, double y) =>
      calibration.imageToBoard.toBoard(ImagePoint(x + crop.x, y + crop.y));
}

/// The convex hull of [points] (Andrew's monotone chain).
List<ImagePoint> convexHull(List<ImagePoint> points) {
  if (points.length < 3) return List.of(points);
  final p = List.of(points)
    ..sort((a, b) => a.x != b.x ? a.x.compareTo(b.x) : a.y.compareTo(b.y));
  double cross(ImagePoint o, ImagePoint a, ImagePoint b) =>
      (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
  List<ImagePoint> half(Iterable<ImagePoint> sorted) {
    final h = <ImagePoint>[];
    for (final q in sorted) {
      while (h.length >= 2 && cross(h[h.length - 2], h.last, q) <= 0) {
        h.removeLast();
      }
      h.add(q);
    }
    return h..removeLast();
  }

  return [...half(p), ...half(p.reversed)];
}
