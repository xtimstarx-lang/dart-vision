import 'dart:math' as math;

import 'package:dart_vision_core/dart_vision_core.dart';

/// The points tapped on the frozen picture and the calibration they give.
///
/// Points are kept in sensor pixels (the coordinates of the vision
/// pipeline); only the screen turns them upright. The first four are K1–K4
/// on the outer edge of the double ring, the optional fifth is the bull.
class CalibrationEditor {
  /// Creates an editor for a frame of [imageWidth] × [imageHeight] pixels.
  CalibrationEditor({
    required this.imageWidth,
    required this.imageHeight,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Number of rim points (K1–K4).
  static const rimCount = 4;

  /// Rim points plus the optional bull.
  static const maxPoints = 5;

  /// Width of the frozen frame.
  final int imageWidth;

  /// Height of the frozen frame.
  final int imageHeight;

  final DateTime Function() _clock;
  final List<ImagePoint> _points = [];
  CalibrationResult? _result;

  /// The point being moved or fine-tuned, if any.
  int? selected;

  /// Tapped points in sensor pixels.
  List<ImagePoint> get points => List.unmodifiable(_points);

  /// Whether another point may be added.
  bool get canAdd => _points.length < maxPoints;

  /// Index of the point the next tap sets (`maxPoints` when all are set).
  int get nextIndex => _points.length;

  /// The check result once K1–K4 are set.
  CalibrationResult? get result => _result;

  /// The calibration, if the points pass all checks.
  Calibration? get calibration => _result?.calibration;

  /// Adds a point (clamped into the frame) and selects it.
  int add(ImagePoint p) {
    if (!canAdd) throw StateError('All points are set');
    _points.add(_clamp(p));
    selected = _points.length - 1;
    _recompute();
    return selected!;
  }

  /// Moves point [i] to [p] (clamped into the frame).
  void move(int i, ImagePoint p) {
    _points[i] = _clamp(p);
    _recompute();
  }

  /// Removes the last point.
  void removeLast() {
    if (_points.isEmpty) return;
    _points.removeLast();
    if (selected != null && selected! >= _points.length) {
      selected = _points.isEmpty ? null : _points.length - 1;
    }
    _recompute();
  }

  /// Removes all points.
  void clear() {
    _points.clear();
    selected = null;
    _result = null;
  }

  /// Index of the point closest to [p] within [maxDistance] sensor pixels.
  int? nearest(ImagePoint p, double maxDistance) {
    int? best;
    var bestDistance = maxDistance;
    for (var i = 0; i < _points.length; i++) {
      final d = _points[i].distanceTo(p);
      if (d <= bestDistance) {
        best = i;
        bestDistance = d;
      }
    }
    return best;
  }

  ImagePoint _clamp(ImagePoint p) => ImagePoint(
    math.min(math.max(p.x, 0), imageWidth.toDouble()),
    math.min(math.max(p.y, 0), imageHeight.toDouble()),
  );

  void _recompute() {
    _result = _points.length < rimCount
        ? null
        : Calibration.compute(
            _points,
            imageWidth: imageWidth,
            imageHeight: imageHeight,
            now: _clock(),
          );
  }
}
