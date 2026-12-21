import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:material_ui/material_ui.dart';

/// Turns a gray camera frame into an image for the screen (still in sensor
/// orientation; [paintFrame] turns it upright).
Future<ui.Image> grayFrameToImage(GrayFrame frame) async {
  final w = frame.width;
  final h = frame.height;
  final rgba = Uint8List(w * h * 4);
  var j = 0;
  for (var y = 0; y < h; y++) {
    final row = y * frame.stride;
    for (var x = 0; x < w; x++) {
      final v = frame.bytes[row + x];
      rgba[j] = v;
      rgba[j + 1] = v;
      rgba[j + 2] = v;
      rgba[j + 3] = 255;
      j += 4;
    }
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: w,
    height: h,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  descriptor.dispose();
  buffer.dispose();
  return image;
}

/// The affine map sensor pixel → upright picture pixel of [r] as a 4×4
/// matrix (column-major) for [Canvas.transform].
Float64List sensorToDisplayMatrix(DisplayRotation r) {
  final o = r.toDisplay(const ImagePoint(0, 0));
  final ex = r.toDisplay(const ImagePoint(1, 0));
  final ey = r.toDisplay(const ImagePoint(0, 1));
  return Float64List.fromList([
    ex.x - o.x, ex.y - o.y, 0, 0, //
    ey.x - o.x, ey.y - o.y, 0, 0, //
    0, 0, 1, 0, //
    o.x, o.y, 0, 1, //
  ]);
}

/// Maps sensor pixels to widget pixels for a picture of [size] that shows
/// the whole frame upright.
class FrameMapping {
  /// Creates the mapping.
  FrameMapping(this.rotation, this.size)
    : scaleX = size.width / rotation.displayWidth,
      scaleY = size.height / rotation.displayHeight;

  /// Turn between frame and screen.
  final DisplayRotation rotation;

  /// Widget size.
  final Size size;

  /// Widget pixels per picture pixel, horizontally.
  final double scaleX;

  /// Widget pixels per picture pixel, vertically.
  final double scaleY;

  /// Sensor pixel → widget pixel.
  Offset toWidget(ImagePoint p) {
    final d = rotation.toDisplay(p);
    return Offset(d.x * scaleX, d.y * scaleY);
  }

  /// Widget pixel → sensor pixel.
  ImagePoint toSensor(Offset o) =>
      rotation.toSensor(ImagePoint(o.dx / scaleX, o.dy / scaleY));
}

/// Draws [image] (sensor orientation) upright over the whole canvas.
void paintFrame(Canvas canvas, FrameMapping m, ui.Image image) {
  canvas
    ..save()
    ..scale(m.scaleX, m.scaleY)
    ..transform(sensorToDisplayMatrix(m.rotation))
    ..drawImage(
      image,
      Offset.zero,
      Paint()..filterQuality = FilterQuality.medium,
    )
    ..restore();
}

/// Draws the projected board wires (rings, segment lines and numbers).
void paintWires(
  Canvas canvas,
  FrameMapping m,
  WireModel wires,
  Color color, {
  double strokeWidth = 1.2,
  bool labels = true,
}) {
  final paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = strokeWidth;
  for (final ring in wires.rings) {
    if (ring.length < 2) continue;
    final path = Path()
      ..moveTo(m.toWidget(ring.first).dx, m.toWidget(ring.first).dy);
    for (final p in ring.skip(1)) {
      final o = m.toWidget(p);
      path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path, paint);
  }
  for (final (a, b) in wires.spokes) {
    canvas.drawLine(m.toWidget(a), m.toWidget(b), paint);
  }
  if (!labels) return;
  for (final MapEntry(key: number, value: p) in wires.labels.entries) {
    final tp = TextPainter(
      text: TextSpan(
        text: '$number',
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final o = m.toWidget(p);
    tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }
}

/// The live overlay: the wire model of a calibration over the preview.
class WireModelPainter extends CustomPainter {
  /// Creates the painter.
  WireModelPainter({
    required this.wires,
    required this.rotation,
    required this.color,
  });

  /// Projected board.
  final WireModel wires;

  /// Turn between frame and screen.
  final DisplayRotation rotation;

  /// Line colour.
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      paintWires(canvas, FrameMapping(rotation, size), wires, color);

  @override
  bool shouldRepaint(WireModelPainter old) =>
      old.wires != wires || old.color != color || old.rotation != rotation;
}
