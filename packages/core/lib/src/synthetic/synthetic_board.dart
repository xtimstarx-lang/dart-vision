import 'dart:math' as math;
import 'dart:typed_data';

import '../board/board_point.dart';
import '../board/board_spec.dart';
import '../board/dart_field.dart';
import '../board/dartboard.dart';
import '../vision/calibration.dart';
import '../vision/gray_frame.dart';
import '../vision/homography.dart';
import '../vision/image_point.dart';
import 'synthetic_camera.dart';

/// Brightness (0–255) of the parts of the SYNTHETIC board.
class BoardShades {
  /// Creates a set of shades; the defaults resemble a gray-converted photo
  /// of a black/cream board with red/green rings.
  const BoardShades({
    this.black = 45,
    this.cream = 185,
    this.red = 88,
    this.green = 100,
    this.surround = 38,
    this.wire = 165,
    this.wall = 140,
  });

  /// Dark single segments.
  final double black;

  /// Light single segments.
  final double cream;

  /// Red rings and the inner bull.
  final double red;

  /// Green rings and the outer bull.
  final double green;

  /// The number ring outside the double ring.
  final double surround;

  /// Wires.
  final double wire;

  /// The wall behind the board.
  final double wall;
}

/// Shape and brightness of a SYNTHETIC dart. Lengths in mm from the board
/// surface outwards, radii are half widths.
class DartStyle {
  /// Creates a style.
  const DartStyle({
    this.pointShade = 130,
    this.barrelShade = 110,
    this.shaftShade = 60,
    this.flightShade = 215,
    this.pointEnd = 25,
    this.barrelEnd = 76,
    this.shaftEnd = 104,
    this.flightEnd = 142,
    this.pointRadius = 1.15,
    this.barrelRadius = 3.4,
    this.shaftRadius = 2.4,
    this.flightRadius = 17,
  });

  /// Bright flights, gray barrel.
  static const bright = DartStyle();

  /// Black barrel, shaft and flights: hard to see on black segments.
  static const dark = DartStyle(
    pointShade: 95,
    barrelShade: 30,
    shaftShade: 25,
    flightShade: 35,
  );

  /// Medium gray throughout: little contrast to the coloured rings.
  static const medium = DartStyle(
    pointShade: 140,
    barrelShade: 150,
    shaftShade: 120,
    flightShade: 125,
  );

  /// Brightness of the steel point.
  final double pointShade;

  /// Brightness of the barrel.
  final double barrelShade;

  /// Brightness of the shaft.
  final double shaftShade;

  /// Brightness of the flight.
  final double flightShade;

  /// Where the visible point ends and the barrel begins.
  final double pointEnd;

  /// End of the barrel.
  final double barrelEnd;

  /// End of the shaft, start of the flight.
  final double shaftEnd;

  /// End of the flight.
  final double flightEnd;

  /// Half width of the steel point.
  final double pointRadius;

  /// Half width of the barrel.
  final double barrelRadius;

  /// Half width of the shaft.
  final double shaftRadius;

  /// Half width of the flight.
  final double flightRadius;

  /// Half width at [z] mm from the tip.
  double radiusAt(double z) {
    if (z < 0 || z > flightEnd) return 0;
    if (z < pointEnd) return pointRadius;
    if (z < barrelEnd) {
      // The barrel tapers towards the point over its first 6 mm.
      final f = math.min(1, (z - pointEnd) / 6);
      return pointRadius + (barrelRadius - pointRadius) * f;
    }
    if (z < shaftEnd) return shaftRadius;
    // The flight opens over 12 mm.
    final f = math.min(1, (z - shaftEnd) / 12);
    return shaftRadius + (flightRadius - shaftRadius) * f;
  }

  /// Brightness at [z] mm from the tip.
  double shadeAt(double z) => z < pointEnd
      ? pointShade
      : z < barrelEnd
      ? barrelShade
      : z < shaftEnd
      ? shaftShade
      : flightShade;
}

/// A SYNTHETIC dart in the board with a known tip.
class SyntheticDart {
  /// A dart whose point enters the board at [tip], leaning by
  /// [tiltDegrees] away from the board's normal towards [tiltTowards]
  /// (degrees clockwise from 12 o'clock).
  const SyntheticDart(
    this.tip, {
    this.tiltDegrees = 0,
    this.tiltTowards = 0,
    this.style = DartStyle.bright,
  });

  /// Where the point enters the board: the true tip.
  final BoardPoint tip;

  /// Angle between dart and board normal.
  final double tiltDegrees;

  /// Direction in which the flight leans.
  final double tiltTowards;

  /// Look of the dart.
  final DartStyle style;

  /// The true field.
  DartField get field => const Dartboard().fieldAt(tip);

  /// Position of the dart's axis [z] mm (along the axis) from the tip.
  (double, double, double) axisAt(double z) {
    final a = tiltDegrees * math.pi / 180;
    final b = tiltTowards * math.pi / 180;
    final side = z * math.sin(a);
    return (
      tip.x + side * math.sin(b),
      tip.y + side * math.cos(b),
      z * math.cos(a),
    );
  }
}

/// A single lamp that makes the SYNTHETIC darts cast shadows.
class SyntheticLamp {
  /// A point [z] mm above the board throws its shadow [z]·([slopeX],
  /// [slopeY]) mm to the side. [strength] is the share of light missing in
  /// the shadow (0 = none, 1 = black).
  const SyntheticLamp({
    this.slopeX = 0.3,
    this.slopeY = -0.5,
    this.strength = 0.35,
  });

  /// Sideways shadow offset per mm of height.
  final double slopeX;

  /// Upward shadow offset per mm of height (negative: lamp from above).
  final double slopeY;

  /// Share of light missing in the shadow.
  final double strength;
}

/// Something large in front of the board, e.g. a hand: a filled ellipse in
/// image pixels.
class SyntheticHand {
  /// Creates the ellipse.
  const SyntheticHand({
    required this.x,
    required this.y,
    this.radiusX = 170,
    this.radiusY = 120,
    this.shade = 160,
  });

  /// Horizontal centre in pixels.
  final double x;

  /// Vertical centre in pixels.
  final double y;

  /// Horizontal radius in pixels.
  final double radiusX;

  /// Vertical radius in pixels.
  final double radiusY;

  /// Brightness.
  final double shade;
}

/// Renders SYNTHETIC gray camera frames of a dartboard with darts whose
/// true tips are known (spec section 6.6, test image generator).
///
/// The board (segments, rings, wires) is drawn by mapping every pixel back
/// to board millimetres with 3 × 3 subsamples; darts are drawn as straight
/// axes with a width profile projected through the same camera. Sensor
/// noise, brightness changes, shadows, a hand and a small shift of the
/// camera can be added.
class SyntheticBoard {
  /// Creates a renderer; [seed] makes the noise reproducible.
  SyntheticBoard(
    this.camera, {
    this.shades = const BoardShades(),
    this.noiseSigma = 2,
    int seed = 1,
  }) : _random = math.Random(seed) {
    final r = math.Random(seed + 7919);
    for (var i = 0; i < _noise.length; i++) {
      // Box–Muller: two uniform values give a normally distributed one.
      final u = 1 - r.nextDouble();
      _noise[i] =
          math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * r.nextDouble());
    }
  }

  /// The camera looking at the board.
  final SyntheticCamera camera;

  /// Brightness of the board's parts.
  final BoardShades shades;

  /// Standard deviation of the sensor noise per pixel.
  final double noiseSigma;

  final math.Random _random;
  final Float32List _noise = Float32List(1 << 14);
  final Map<(double, double), Float32List> _boards = {};

  /// The exact calibration of this camera, as if K1–K4 and the bull had
  /// been tapped perfectly.
  Calibration get calibration => Calibration.compute(
    [
      for (final p in [
        ...CalibrationTargets.rimPoints(),
        CalibrationTargets.bull,
      ])
        camera.imageOf(p),
    ],
    imageWidth: camera.width,
    imageHeight: camera.height,
    now: DateTime.utc(2026),
  ).calibration!;

  /// Renders one frame.
  ///
  /// [gain] and [offset] change the brightness of the whole picture,
  /// [shift] moves the picture by that many pixels (the phone slipped).
  GrayFrame render({
    List<SyntheticDart> darts = const [],
    SyntheticLamp? lamp,
    SyntheticHand? hand,
    double gain = 1,
    double offset = 0,
    (double, double) shift = (0, 0),
    int timestampMicros = 0,
  }) {
    final w = camera.width;
    final h = camera.height;
    final img = Float32List.fromList(
      _boards.putIfAbsent(shift, () => _renderBoard(shift)),
    );
    if (lamp != null) {
      for (final d in darts) {
        _drawShadow(img, d, lamp, shift);
      }
    }
    for (final d in darts) {
      _drawDart(img, d, shift);
    }
    if (hand != null) _drawHand(img, hand);
    final out = Uint8List(w * h);
    var k = _random.nextInt(_noise.length);
    for (var i = 0; i < out.length; i++) {
      if (i % 977 == 0) k = _random.nextInt(_noise.length);
      final v =
          img[i] * gain + offset + _noise[k++ & 0x3fff] * noiseSigma + 0.5;
      out[i] = v < 0
          ? 0
          : v > 255
          ? 255
          : v.toInt();
    }
    return GrayFrame(
      width: w,
      height: h,
      bytes: out,
      timestampMicros: timestampMicros,
    );
  }

  Float32List _renderBoard((double, double) shift) {
    final w = camera.width;
    final h = camera.height;
    final m = camera.boardToImage.inverse().m;
    final out = Float32List(w * h);
    const sub = 3;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        var sum = 0.0;
        for (var sy = 0; sy < sub; sy++) {
          final v = y + (sy + 0.5) / sub - 0.5 - shift.$2;
          for (var sx = 0; sx < sub; sx++) {
            final u = x + (sx + 0.5) / sub - 0.5 - shift.$1;
            final q = m[6] * u + m[7] * v + m[8];
            sum += _shade(
              (m[0] * u + m[1] * v + m[2]) / q,
              (m[3] * u + m[4] * v + m[5]) / q,
            );
          }
        }
        out[y * w + x] = sum / (sub * sub);
      }
    }
    return out;
  }

  static const _spec = BoardSpec.standard;
  static final _rings = _spec.ringRadii;

  double _shade(double x, double y) {
    final r = math.sqrt(x * x + y * y);
    if (r > 225) return shades.wall;
    if (r > _spec.doubleOuterRadius + 0.6) return shades.surround;
    for (final ring in _rings) {
      if ((r - ring).abs() < 0.6) return shades.wire;
    }
    if (r <= _spec.innerBullRadius) return shades.red;
    if (r <= _spec.outerBullRadius) return shades.green;
    final a = (math.atan2(x, y) * 180 / math.pi + 369) % 360;
    final within = a % 18;
    final edge = math.min(within, 18 - within) * math.pi / 180 * r;
    if (edge < 0.6) return shades.wire;
    final even = (a ~/ 18).isEven;
    final ring =
        (r >= _spec.tripleInnerRadius && r <= _spec.tripleOuterRadius) ||
        r >= _spec.doubleInnerRadius;
    if (ring) return even ? shades.red : shades.green;
    return even ? shades.black : shades.cream;
  }

  void _drawDart(Float32List img, SyntheticDart d, (double, double) shift) {
    final s = d.style;
    // The axis is a straight line in the image too, but equal steps along
    // the dart are not equal steps in the image: tabulate them.
    const step = 1.0;
    final n = (s.flightEnd / step).round() + 1;
    final px = Float64List(n);
    final radius = Float64List(n);
    final p0 = _project(d.axisAt(0), shift);
    final p1 = _project(d.axisAt(s.flightEnd), shift);
    final len = p0.distanceTo(p1);
    if (len < 1e-6) return;
    final ux = (p1.x - p0.x) / len;
    final uy = (p1.y - p0.y) / len;
    var maxR = 0.0;
    for (var i = 0; i < n; i++) {
      final a = d.axisAt(i * step);
      final p = _project(a, shift);
      px[i] = (p.x - p0.x) * ux + (p.y - p0.y) * uy;
      radius[i] = s.radiusAt(i * step) * camera.focal / _depth(a);
      maxR = math.max(maxR, radius[i]);
    }
    final w = camera.width;
    final h = camera.height;
    final m = maxR + 2;
    final x0 = math.max(0, (math.min(p0.x, p1.x) - m).floor());
    final x1 = math.min(w - 1, (math.max(p0.x, p1.x) + m).ceil());
    final y0 = math.max(0, (math.min(p0.y, p1.y) - m).floor());
    final y1 = math.min(h - 1, (math.max(p0.y, p1.y) + m).ceil());
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        final dx = x - p0.x;
        final dy = y - p0.y;
        final t = dx * ux + dy * uy;
        if (t < -1 || t > len + 1) continue;
        final off = (dx * uy - dy * ux).abs();
        if (off > m) continue;
        // Position along the dart by linear interpolation in the table.
        var lo = 0;
        var hi = n - 1;
        while (hi - lo > 1) {
          final mid = (lo + hi) >> 1;
          if (px[mid] <= t) {
            lo = mid;
          } else {
            hi = mid;
          }
        }
        final z = lo * step;
        // Coverage with a one-pixel soft edge, across and at both ends.
        final across = (radius[lo] - off + 0.5).clamp(0.0, 1.0);
        final ends = math.min(t + 0.5, len - t + 0.5).clamp(0.0, 1.0);
        // Thinner than a pixel: covers only part of it.
        final thin = math.min(1.0, radius[lo] * 2);
        final c = across * ends * thin;
        if (c <= 0) continue;
        final i = y * w + x;
        img[i] = img[i] * (1 - c) + s.shadeAt(z) * c;
      }
    }
  }

  void _drawShadow(
    Float32List img,
    SyntheticDart d,
    SyntheticLamp lamp,
    (double, double) shift,
  ) {
    final (ex, ey, ez) = d.axisAt(d.style.flightEnd);
    final endX = ex + ez * lamp.slopeX;
    final endY = ey + ez * lamp.slopeY;
    final dx = endX - d.tip.x;
    final dy = endY - d.tip.y;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1) return;
    final m = camera.boardToImage.inverse().m;
    final w = camera.width;
    final h = camera.height;
    final r = d.style.flightRadius;
    var x0 = w;
    var x1 = 0;
    var y0 = h;
    var y1 = 0;
    for (final (bx, by) in [
      (d.tip.x - r, d.tip.y - r),
      (d.tip.x + r, d.tip.y + r),
      (d.tip.x - r, d.tip.y + r),
      (d.tip.x + r, d.tip.y - r),
      (endX - r, endY - r),
      (endX + r, endY + r),
      (endX - r, endY + r),
      (endX + r, endY - r),
    ]) {
      final p = _project((bx, by, 0), shift);
      x0 = math.min(x0, p.x.floor());
      x1 = math.max(x1, p.x.ceil());
      y0 = math.min(y0, p.y.floor());
      y1 = math.max(y1, p.y.ceil());
    }
    for (var y = math.max(0, y0); y <= math.min(h - 1, y1); y++) {
      for (var x = math.max(0, x0); x <= math.min(w - 1, x1); x++) {
        final u = x - shift.$1;
        final v = y - shift.$2;
        final q = m[6] * u + m[7] * v + m[8];
        final bx = (m[0] * u + m[1] * v + m[2]) / q - d.tip.x;
        final by = (m[3] * u + m[4] * v + m[5]) / q - d.tip.y;
        final t = (bx * dx + by * dy) / len;
        if (t < 0 || t > len || bx * bx + by * by > 230 * 230) continue;
        final off = (bx * dy - by * dx).abs() / len;
        // Half shadow: the edge gets softer with the distance to the board.
        final soft = 0.6 + 3 * t / len;
        final rad = d.style.radiusAt(t / len * d.style.flightEnd);
        final c = ((rad - off) / soft + 0.5).clamp(0.0, 1.0);
        if (c > 0) img[y * w + x] *= 1 - lamp.strength * c;
      }
    }
  }

  void _drawHand(Float32List img, SyntheticHand hand) {
    final w = camera.width;
    for (var y = 0; y < camera.height; y++) {
      final dy = (y - hand.y) / hand.radiusY;
      if (dy * dy > 1) continue;
      for (var x = 0; x < w; x++) {
        final dx = (x - hand.x) / hand.radiusX;
        final q = dx * dx + dy * dy;
        if (q <= 1) img[y * w + x] = hand.shade * (1 - 0.25 * q);
      }
    }
  }

  double _depth((double, double, double) p) =>
      camera.rotation[2][0] * p.$1 +
      camera.rotation[2][1] * p.$2 +
      camera.rotation[2][2] * p.$3 +
      camera.translation[2];

  ImagePoint _project((double, double, double) p, (double, double) shift) {
    final q = camera.project(p.$1, p.$2, p.$3);
    return ImagePoint(q.x + shift.$1, q.y + shift.$2);
  }

  /// The true tip of [dart] in image pixels.
  ImagePoint tipOf(SyntheticDart dart) => camera.imageOf(dart.tip);

  /// The board→image homography of the camera.
  Homography get boardToImage => camera.boardToImage;
}
