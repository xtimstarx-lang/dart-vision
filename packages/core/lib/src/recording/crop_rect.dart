import 'dart:math' as math;

import '../vision/calibration.dart';

/// A rectangle of whole pixels in a camera frame.
class CropRect {
  /// Creates a rectangle.
  const CropRect(this.x, this.y, this.width, this.height);

  /// The whole frame.
  const CropRect.full(this.width, this.height) : x = 0, y = 0;

  /// Restores a rectangle from [toJson] (`[x, y, width, height]`).
  factory CropRect.fromJson(List<Object?> json) => CropRect(
    (json[0]! as num).toInt(),
    (json[1]! as num).toInt(),
    (json[2]! as num).toInt(),
    (json[3]! as num).toInt(),
  );

  /// The rectangle around the board (number ring included) plus
  /// [marginFraction] of its size on every side, clipped to the frame.
  /// The whole frame if the board outline cannot be projected.
  factory CropRect.aroundBoard(
    Calibration c, {
    double marginFraction = 0.05,
    double radiusMm = Calibration.motionRegionRadiusMm,
  }) {
    final outline = c.outline(radiusMm);
    if (outline == null) return CropRect.full(c.imageWidth, c.imageHeight);
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    for (final p in outline) {
      minX = math.min(minX, p.x);
      minY = math.min(minY, p.y);
      maxX = math.max(maxX, p.x);
      maxY = math.max(maxY, p.y);
    }
    final mx = (maxX - minX) * marginFraction;
    final my = (maxY - minY) * marginFraction;
    final x0 = math.max(0, (minX - mx).floor());
    final y0 = math.max(0, (minY - my).floor());
    final x1 = math.min(c.imageWidth, (maxX + mx).ceil());
    final y1 = math.min(c.imageHeight, (maxY + my).ceil());
    if (x1 <= x0 || y1 <= y0) return CropRect.full(c.imageWidth, c.imageHeight);
    return CropRect(x0, y0, x1 - x0, y1 - y0);
  }

  /// The smallest rectangle that contains this one and [other].
  CropRect union(CropRect other) {
    final x0 = math.min(x, other.x);
    final y0 = math.min(y, other.y);
    return CropRect(
      x0,
      y0,
      math.max(x + width, other.x + other.width) - x0,
      math.max(y + height, other.y + other.height) - y0,
    );
  }

  /// Left edge.
  final int x;

  /// Top edge.
  final int y;

  /// Width.
  final int width;

  /// Height.
  final int height;

  /// JSON representation `[x, y, width, height]`.
  List<int> toJson() => [x, y, width, height];

  @override
  bool operator ==(Object other) =>
      other is CropRect &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(x, y, width, height);

  @override
  String toString() => 'CropRect($x, $y, $width × $height)';
}
