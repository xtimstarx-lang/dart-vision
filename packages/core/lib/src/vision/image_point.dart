import 'dart:math' as math;

/// A position in a camera image, in pixels: x to the right, y downwards,
/// origin in the top-left corner, sensor orientation.
class ImagePoint {
  /// Creates a point.
  const ImagePoint(this.x, this.y);

  /// Restores a point from [toJson].
  factory ImagePoint.fromJson(List<Object?> json) =>
      ImagePoint((json[0]! as num).toDouble(), (json[1]! as num).toDouble());

  /// Horizontal position in pixels.
  final double x;

  /// Vertical position in pixels (downwards).
  final double y;

  /// Euclidean distance in pixels.
  double distanceTo(ImagePoint other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  /// The point scaled by [factor] (e.g. into a shrunk frame).
  ImagePoint scaled(double factor) => ImagePoint(x * factor, y * factor);

  /// JSON representation `[x, y]`.
  List<double> toJson() => [x, y];

  @override
  bool operator ==(Object other) =>
      other is ImagePoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() =>
      'ImagePoint(${x.toStringAsFixed(1)}, ${y.toStringAsFixed(1)})';
}

/// Converts between sensor image coordinates and the upright picture shown
/// on the screen, which is the sensor image rotated clockwise by
/// [quarterTurns] × 90°.
class DisplayRotation {
  /// Creates the mapping for a sensor image of [sensorWidth] ×
  /// [sensorHeight] pixels.
  const DisplayRotation(this.quarterTurns, this.sensorWidth, this.sensorHeight);

  /// The turn that shows a camera frame upright on a screen held in
  /// portrait.
  ///
  /// A landscape frame (Android delivers frames in sensor orientation) is
  /// turned by [sensorOrientation]; a frame that is already portrait (iOS
  /// turns the stream to the device orientation) is shown as it is. A
  /// landscape frame with a sensor orientation of 0° or 180° cannot be
  /// shown upright without a quarter turn; it gets one clockwise turn.
  factory DisplayRotation.portrait({
    required int frameWidth,
    required int frameHeight,
    required int sensorOrientation,
  }) {
    if (frameWidth <= frameHeight) {
      return DisplayRotation(0, frameWidth, frameHeight);
    }
    final q = (sensorOrientation ~/ 90) % 4;
    return DisplayRotation(q.isOdd ? q : 1, frameWidth, frameHeight);
  }

  /// Clockwise quarter turns (0–3).
  final int quarterTurns;

  /// Sensor image width.
  final int sensorWidth;

  /// Sensor image height.
  final int sensorHeight;

  int get _q => quarterTurns % 4;

  /// Width of the upright picture.
  int get displayWidth => _q.isOdd ? sensorHeight : sensorWidth;

  /// Height of the upright picture.
  int get displayHeight => _q.isOdd ? sensorWidth : sensorHeight;

  /// Sensor point → point in the upright picture.
  ImagePoint toDisplay(ImagePoint p) {
    final w = sensorWidth.toDouble();
    final h = sensorHeight.toDouble();
    return switch (_q) {
      0 => p,
      1 => ImagePoint(h - p.y, p.x),
      2 => ImagePoint(w - p.x, h - p.y),
      _ => ImagePoint(p.y, w - p.x),
    };
  }

  /// Point in the upright picture → sensor point.
  ImagePoint toSensor(ImagePoint d) {
    final w = sensorWidth.toDouble();
    final h = sensorHeight.toDouble();
    return switch (_q) {
      0 => d,
      1 => ImagePoint(d.y, h - d.x),
      2 => ImagePoint(w - d.x, h - d.y),
      _ => ImagePoint(w - d.y, d.x),
    };
  }
}
