import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'gray_frame.dart';
import 'image_point.dart';

/// Small pictures of the calibration points, used to notice when the phone
/// was moved after the calibration (spec section 6.6, step 8).
///
/// Each patch is searched again around its old place with normalised
/// cross-correlation (NCC). NCC compares the pattern, not the brightness:
/// it is 1 for the same pattern however much brighter or darker, about 0
/// for unrelated ones.
class CameraAnchors {
  /// Creates anchors from their parts.
  CameraAnchors({required this.radius, required this.patches}) {
    final n = (2 * radius + 1) * (2 * radius + 1);
    for (final p in patches) {
      if (p.pixels.length != n) {
        throw ArgumentError('A patch needs $n pixels');
      }
    }
  }

  /// Cuts patches of ±[radius] pixels around [points] out of [frame].
  /// Points too close to the edge are left out.
  factory CameraAnchors.fromFrame(
    GrayFrame frame,
    List<ImagePoint> points, {
    int radius = 12,
  }) {
    final size = 2 * radius + 1;
    final patches = <AnchorPatch>[];
    for (final p in points) {
      final cx = p.x.round();
      final cy = p.y.round();
      if (cx < radius ||
          cy < radius ||
          cx >= frame.width - radius ||
          cy >= frame.height - radius) {
        continue;
      }
      final out = Uint8List(size * size);
      for (var y = 0; y < size; y++) {
        final from = (cy - radius + y) * frame.stride + cx - radius;
        out.setRange(y * size, (y + 1) * size, frame.bytes, from);
      }
      patches.add(AnchorPatch(cx, cy, out));
    }
    return CameraAnchors(radius: radius, patches: patches);
  }

  /// Restores anchors from [toJson].
  factory CameraAnchors.fromJson(Map<String, Object?> json) => CameraAnchors(
    radius: (json['radius']! as num).toInt(),
    patches: [
      for (final p in json['patches']! as List<Object?>)
        AnchorPatch.fromJson(p! as Map<String, Object?>),
    ],
  );

  /// A patch is `2 · radius + 1` pixels wide and high.
  final int radius;

  /// The patches.
  final List<AnchorPatch> patches;

  /// NCC from which a patch counts as found again.
  static const minCorrelation = 0.75;

  /// Looks for all patches in [frame], up to [search] pixels from their old
  /// place. Returns `null` if fewer than half of them (or fewer than two)
  /// are found again, e.g. because someone stands in front of the board.
  CameraShift? measure(GrayFrame frame, {int search = 10}) {
    final shifts = <AnchorShift>[];
    for (final p in patches) {
      final s = _find(frame, p, search);
      if (s != null) shifts.add(s);
    }
    if (shifts.length < 2 || shifts.length * 2 < patches.length) return null;
    return CameraShift(shifts);
  }

  AnchorShift? _find(GrayFrame frame, AnchorPatch patch, int search) {
    final size = 2 * radius + 1;
    final n = size * size;
    var mean = 0.0;
    for (final v in patch.pixels) {
      mean += v;
    }
    mean /= n;
    final t = Float64List(n);
    var tt = 0.0;
    for (var i = 0; i < n; i++) {
      t[i] = patch.pixels[i] - mean;
      tt += t[i] * t[i];
    }
    if (tt < 1) return null;

    final span = 2 * search + 1;
    final scores = Float64List(span * span)..fillRange(0, span * span, -1);
    var best = -1.0;
    var bx = 0;
    var by = 0;
    for (var dy = -search; dy <= search; dy++) {
      final y0 = patch.y + dy - radius;
      if (y0 < 0 || y0 + size > frame.height) continue;
      for (var dx = -search; dx <= search; dx++) {
        final x0 = patch.x + dx - radius;
        if (x0 < 0 || x0 + size > frame.width) continue;
        var sum = 0.0;
        var squares = 0.0;
        var cross = 0.0;
        var i = 0;
        for (var y = 0; y < size; y++) {
          var j = (y0 + y) * frame.stride + x0;
          for (var x = 0; x < size; x++) {
            final v = frame.bytes[j++].toDouble();
            sum += v;
            squares += v * v;
            cross += v * t[i++];
          }
        }
        final variance = squares - sum * sum / n;
        if (variance < 1) continue;
        final score = cross / math.sqrt(variance * tt);
        scores[(dy + search) * span + dx + search] = score;
        if (score > best) {
          best = score;
          bx = dx;
          by = dy;
        }
      }
    }
    if (best < minCorrelation) return null;

    // Fraction of a pixel: vertex of a parabola through the best score and
    // its neighbours.
    double vertex(double a, double b, double c) {
      final d = a - 2 * b + c;
      return d >= -1e-12 ? 0 : ((a - c) / (2 * d)).clamp(-0.5, 0.5);
    }

    final k = (by + search) * span + bx + search;
    final fx = bx.abs() < search
        ? vertex(scores[k - 1], best, scores[k + 1])
        : 0.0;
    final fy = by.abs() < search
        ? vertex(scores[k - span], best, scores[k + span])
        : 0.0;
    return AnchorShift(dx: bx + fx, dy: by + fy, correlation: best);
  }

  /// JSON representation; the pixels are stored as Base64.
  Map<String, Object?> toJson() => {
    'radius': radius,
    'patches': [for (final p in patches) p.toJson()],
  };
}

/// One patch: its centre in frame pixels and its brightness values.
class AnchorPatch {
  /// Creates a patch.
  const AnchorPatch(this.x, this.y, this.pixels);

  /// Restores a patch from [toJson].
  factory AnchorPatch.fromJson(Map<String, Object?> json) => AnchorPatch(
    (json['x']! as num).toInt(),
    (json['y']! as num).toInt(),
    base64Decode(json['pixels']! as String),
  );

  /// Horizontal centre.
  final int x;

  /// Vertical centre.
  final int y;

  /// Brightness, row by row.
  final Uint8List pixels;

  /// JSON representation.
  Map<String, Object?> toJson() => {
    'x': x,
    'y': y,
    'pixels': base64Encode(pixels),
  };
}

/// Where one patch was found again.
class AnchorShift {
  /// Creates a result.
  const AnchorShift({
    required this.dx,
    required this.dy,
    required this.correlation,
  });

  /// Shift to the right in pixels.
  final double dx;

  /// Shift downwards in pixels.
  final double dy;

  /// NCC at the best place (up to 1).
  final double correlation;

  /// Length of the shift in pixels.
  double get length => math.sqrt(dx * dx + dy * dy);
}

/// How far the picture moved since the calibration.
class CameraShift {
  /// Creates the result from the single [anchors].
  const CameraShift(this.anchors);

  /// The patches that were found again.
  final List<AnchorShift> anchors;

  /// Median of the shift lengths: a single wrong match does not matter.
  double get pixels {
    final l = [for (final a in anchors) a.length]..sort();
    final m = l.length ~/ 2;
    return l.length.isOdd ? l[m] : (l[m - 1] + l[m]) / 2;
  }
}
