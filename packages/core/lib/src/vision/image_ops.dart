import 'dart:math' as math;
import 'dart:typed_data';

import 'image_point.dart';

/// 3×3 box blur: every output pixel is the rounded mean of its 3×3
/// neighbourhood. At the border the image is extended by repeating the
/// edge pixels. [src] and [dst] are packed `width × height` buffers and must
/// be different lists. [scratch] (at least `width × height` entries) can be
/// passed in to avoid an allocation per call.
///
/// The filter is separable: first sum three pixels horizontally, then three
/// of those sums vertically, so each pixel costs 6 additions instead of 9.
void boxBlur3x3(
  Uint8List src,
  Uint8List dst,
  int width,
  int height, {
  Uint16List? scratch,
}) {
  final n = width * height;
  if (src.length < n || dst.length < n) {
    throw ArgumentError('Buffers smaller than ${width}x$height');
  }
  if (identical(src, dst)) throw ArgumentError('src and dst must differ');
  final rows = scratch != null && scratch.length >= n ? scratch : Uint16List(n);

  // Horizontal sums.
  for (var y = 0; y < height; y++) {
    final r = y * width;
    if (width == 1) {
      rows[r] = src[r] * 3;
      continue;
    }
    rows[r] = src[r] * 2 + src[r + 1];
    for (var x = 1; x < width - 1; x++) {
      rows[r + x] = src[r + x - 1] + src[r + x] + src[r + x + 1];
    }
    rows[r + width - 1] = src[r + width - 2] + src[r + width - 1] * 2;
  }

  // Vertical sums of the horizontal sums, divided by 9 with rounding.
  for (var y = 0; y < height; y++) {
    final up = (y == 0 ? 0 : y - 1) * width;
    final mid = y * width;
    final down = (y == height - 1 ? y : y + 1) * width;
    for (var x = 0; x < width; x++) {
      dst[mid + x] = (rows[up + x] + rows[mid + x] + rows[down + x] + 4) ~/ 9;
    }
  }
}

/// A mask (1 = inside, 0 = outside) for the ellipse with centre
/// ([cx], [cy]) and radii [rx], [ry], in a packed `width × height` buffer.
/// Used to restrict motion measurement to the board area.
Uint8List ellipseMask(
  int width,
  int height, {
  required double cx,
  required double cy,
  required double rx,
  required double ry,
}) {
  final mask = Uint8List(width * height);
  if (rx <= 0 || ry <= 0) return mask;
  for (var y = 0; y < height; y++) {
    final dy = (y + 0.5 - cy) / ry;
    final dy2 = dy * dy;
    if (dy2 > 1) continue;
    for (var x = 0; x < width; x++) {
      final dx = (x + 0.5 - cx) / rx;
      if (dx * dx + dy2 <= 1) mask[y * width + x] = 1;
    }
  }
  return mask;
}

/// A mask (1 = inside, 0 = outside) of the polygon [points] in a packed
/// `width × height` buffer (even-odd rule, pixel centres). Used for the
/// board area seen in perspective.
Uint8List polygonMask(int width, int height, List<ImagePoint> points) {
  final mask = Uint8List(width * height);
  if (points.length < 3) return mask;
  final crossings = <double>[];
  for (var y = 0; y < height; y++) {
    final cy = y + 0.5;
    crossings.clear();
    for (var i = 0; i < points.length; i++) {
      final a = points[i];
      final b = points[(i + 1) % points.length];
      if ((a.y <= cy && b.y > cy) || (b.y <= cy && a.y > cy)) {
        crossings.add(a.x + (cy - a.y) / (b.y - a.y) * (b.x - a.x));
      }
    }
    crossings.sort();
    for (var k = 0; k + 1 < crossings.length; k += 2) {
      final x0 = math.max(0, (crossings[k] - 0.5).ceil());
      final x1 = math.min(width - 1, (crossings[k + 1] - 0.5).floor());
      if (x1 >= x0) mask.fillRange(y * width + x0, y * width + x1 + 1, 1);
    }
  }
  return mask;
}
