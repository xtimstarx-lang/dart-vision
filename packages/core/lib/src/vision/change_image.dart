import 'dart:math' as math;
import 'dart:typed_data';

import 'image_ops.dart';
import 'vision_config.dart';

/// What changed between a reference picture and a later still picture
/// (steps 1–3 of the classic dart detection, spec section 6.6).
///
/// 1. Smooth both pictures (3 × 3).
/// 2. Match brightness: fit `reference ≈ gain · current + offset` to the
///    pixels that did not change (least squares, outliers left out).
/// 3. Difference, reduced where the reference has edges: a shift by
///    [VisionConfig.shiftTolerancePx] must not count as a change.
/// 4. Low threshold from the noise (median absolute deviation), high
///    threshold after Otsu. Something changed if an area exceeds the low
///    one and contains a core above the high one (hysteresis). Fainter
///    areas next to it still count as parts, because the thin steel point
///    of a dart often has little contrast and may be cut off from the rest.
/// 5. Morphology: opening of the cores against single pixels, closing of
///    the areas against small gaps.
/// 6. Connected areas; those of only a few pixels are dropped.
class ChangeImage {
  ChangeImage._({
    required this.width,
    required this.height,
    required this.reference,
    required this.current,
    required this.difference,
    required this.mask,
    required this.veil,
    required this.gain,
    required this.offset,
    required this.sigma,
    required this.low,
    required this.high,
    required this.changedFraction,
    required this.blobs,
  });

  /// Compares [current] with [reference]. All buffers are packed
  /// `width × height`; only pixels with [region] ≠ 0 count ([regionCount]
  /// of them).
  factory ChangeImage.compute({
    required Uint8List reference,
    required Uint8List current,
    required int width,
    required int height,
    required Uint8List region,
    required int regionCount,
    VisionConfig config = const VisionConfig(),
    int minPartPixels = 8,
    int minBlobPixels = 30,
    int minCorePixels = 6,
  }) {
    final n = width * height;
    final ref = Uint8List(n);
    final cur = Uint8List(n);
    final scratch = Uint16List(n);
    boxBlur3x3(reference, ref, width, height, scratch: scratch);
    boxBlur3x3(current, cur, width, height, scratch: scratch);

    final (gain, offset, sigma) = _matchBrightness(ref, cur, region);
    // Brightness of the current picture as the reference would show it.
    final lut = Int16List(256);
    for (var v = 0; v < 256; v++) {
      lut[v] = (gain * v + offset).round().clamp(0, 255);
    }
    for (var i = 0; i < n; i++) {
      cur[i] = lut[cur[i]];
    }

    final range = _localRange(ref, width, height);
    // Tolerance per pixel in 1/256: half the local range is about the
    // brightness step per pixel, because the picture was smoothed.
    final tol = (config.shiftTolerancePx * 128).round();
    final diff = Uint8List(n);
    final hist = Int32List(256);
    for (var i = 0; i < n; i++) {
      if (region[i] == 0) continue;
      final d = (cur[i] - ref[i]).abs() - ((range[i] * tol) >> 8);
      final v = d <= 0 ? 0 : math.min(d, 255);
      diff[i] = v;
      hist[v]++;
    }

    final low = math.max(
      config.minChangeThreshold,
      (config.changeNoiseFactor * sigma).round(),
    );
    final high = otsuThreshold(hist).clamp(low + low ~/ 2, low + 40);

    var changed = 0;
    for (var v = low + 1; v < 256; v++) {
      changed += hist[v];
    }

    final loose = Uint8List(n);
    final core = Uint8List(n);
    final veil = Uint8List(n);
    for (var i = 0; i < n; i++) {
      final d = diff[i];
      if (d > low) loose[i] = 1;
      if (d > high) core[i] = 1;
      // A shadow takes away a share of the light: 5–60 % darker.
      final r = ref[i];
      final c = cur[i] * 20;
      if (c <= r * 19 && c >= r * 8) veil[i] = 1;
    }
    final closed = _erode(_dilate(loose, width, height), width, height);
    final opened = _dropLonely(core, width, height);
    final mask = Uint8List(n);
    final blobs = _label(closed, opened, width, height)
      ..removeWhere((b) => b.pixels.length < minPartPixels);
    for (final b in blobs) {
      for (final i in b.pixels) {
        mask[i] = 1;
      }
    }
    blobs
      ..removeWhere(
        (b) => b.pixels.length < minBlobPixels || b.corePixels < minCorePixels,
      )
      ..sort((a, b) => b.pixels.length.compareTo(a.pixels.length));
    return ChangeImage._(
      width: width,
      height: height,
      reference: ref,
      current: cur,
      difference: diff,
      mask: mask,
      veil: veil,
      gain: gain,
      offset: offset,
      sigma: sigma,
      low: low,
      high: high,
      changedFraction: regionCount == 0 ? 0 : changed / regionCount,
      blobs: blobs,
    );
  }

  /// Width of all images.
  final int width;

  /// Height of all images.
  final int height;

  /// The smoothed reference.
  final Uint8List reference;

  /// The smoothed current picture with its brightness matched to the
  /// reference.
  final Uint8List current;

  /// Brightness difference per pixel (0–255) after matching brightness and
  /// subtracting the shift tolerance.
  final Uint8List difference;

  /// 1 = changed: all areas, including faint parts without a core.
  final Uint8List mask;

  /// 1 = darker than before by a share that a shadow could cause. Also set
  /// on gray darts in front of bright fields, so only a hint. Set without
  /// regard to [mask].
  final Uint8List veil;

  /// Factor of the brightness match.
  final double gain;

  /// Offset of the brightness match.
  final double offset;

  /// Noise of the unchanged pixels (standard deviation, robust estimate).
  final double sigma;

  /// Threshold for belonging to a changed area.
  final int low;

  /// Threshold for the core of a changed area.
  final int high;

  /// Share of the region's pixels above [low].
  final double changedFraction;

  /// Changed areas with a core, largest first. Empty: nothing changed.
  final List<ChangeBlob> blobs;

  /// Fits `ref ≈ gain · cur + offset`; returns also σ of the rest.
  static (double, double, double) _matchBrightness(
    Uint8List ref,
    Uint8List cur,
    Uint8List region,
  ) {
    // Joint histogram would be 64k entries; a sample of every third pixel is
    // plenty for two parameters.
    const step = 3;
    final hist = Int32List(511);
    var gain = 1.0;
    var offset = 0.0;
    var sigma = 0.0;
    for (var pass = 0; pass < 4; pass++) {
      hist.fillRange(0, 511, 0);
      var count = 0;
      for (var i = 0; i < ref.length; i += step) {
        if (region[i] == 0) continue;
        final d = (ref[i] - gain * cur[i] - offset).round().clamp(-255, 255);
        hist[d + 255]++;
        count++;
      }
      if (count < 100) return (1, 0, 0);
      final median = _median(hist, count) - 255;
      final dev = Int32List(511);
      for (var v = 0; v < 511; v++) {
        if (hist[v] != 0) dev[(v - 255 - median).abs()] += hist[v];
      }
      sigma = 1.4826 * _medianFine(dev, count);
      if (pass == 3) break;
      if (pass == 0) {
        offset += median;
        continue;
      }
      final limit = math.max(8, 3 * sigma);
      var sx = 0.0;
      var sy = 0.0;
      var sxx = 0.0;
      var sxy = 0.0;
      var m = 0;
      for (var i = 0; i < ref.length; i += step) {
        if (region[i] == 0) continue;
        final x = cur[i].toDouble();
        final y = ref[i].toDouble();
        if ((y - gain * x - offset).abs() > limit) continue;
        sx += x;
        sy += y;
        sxx += x * x;
        sxy += x * y;
        m++;
      }
      final det = m * sxx - sx * sx;
      if (m < 100 || det <= 1e-6 * m * m) break;
      gain = ((m * sxy - sx * sy) / det).clamp(0.5, 2.0);
      offset = (sy - gain * sx) / m;
    }
    return (gain, offset, sigma);
  }

  static int _median(Int32List hist, int count) {
    var seen = 0;
    for (var v = 0; v < hist.length; v++) {
      seen += hist[v];
      if (seen * 2 >= count) return v;
    }
    return hist.length - 1;
  }

  /// Median of a histogram of whole numbers, interpolated within its bin:
  /// with little noise the plain median would jump between 0 and 1.
  static double _medianFine(Int32List hist, int count) {
    var seen = 0;
    for (var v = 0; v < hist.length; v++) {
      if ((seen + hist[v]) * 2 >= count && hist[v] > 0) {
        final inside = (count / 2 - seen) / hist[v];
        // Bin 0 holds |d| < 0.5, bin v holds v − 0.5 … v + 0.5.
        return v == 0 ? 0.5 * inside : v - 0.5 + inside;
      }
      seen += hist[v];
    }
    return 0;
  }

  /// Largest minus smallest value in the 3 × 3 neighbourhood.
  static Uint8List _localRange(Uint8List src, int w, int h) {
    final n = w * h;
    final lo = Uint8List(n);
    final hi = Uint8List(n);
    for (var y = 0; y < h; y++) {
      final r = y * w;
      for (var x = 0; x < w; x++) {
        final a = src[r + (x == 0 ? 0 : x - 1)];
        final b = src[r + x];
        final c = src[r + (x == w - 1 ? x : x + 1)];
        lo[r + x] = a < b ? (a < c ? a : c) : (b < c ? b : c);
        hi[r + x] = a > b ? (a > c ? a : c) : (b > c ? b : c);
      }
    }
    final out = Uint8List(n);
    for (var y = 0; y < h; y++) {
      final up = (y == 0 ? 0 : y - 1) * w;
      final mid = y * w;
      final down = (y == h - 1 ? y : y + 1) * w;
      for (var x = 0; x < w; x++) {
        final a = lo[up + x];
        final b = lo[mid + x];
        final c = lo[down + x];
        final mn = a < b ? (a < c ? a : c) : (b < c ? b : c);
        final d = hi[up + x];
        final e = hi[mid + x];
        final f = hi[down + x];
        final mx = d > e ? (d > f ? d : f) : (e > f ? e : f);
        out[mid + x] = mx - mn;
      }
    }
    return out;
  }

  static Uint8List _dilate(Uint8List src, int w, int h) =>
      _rank(src, w, h, any: true);

  static Uint8List _erode(Uint8List src, int w, int h) =>
      _rank(src, w, h, any: false);

  /// 3 × 3 dilation ([any]) or erosion of a 0/1 image, one axis at a time.
  static Uint8List _rank(Uint8List src, int w, int h, {required bool any}) {
    final n = w * h;
    final tmp = Uint8List(n);
    final out = Uint8List(n);
    for (var y = 0; y < h; y++) {
      final r = y * w;
      for (var x = 0; x < w; x++) {
        final a = src[r + (x == 0 ? 0 : x - 1)];
        final b = src[r + x];
        final c = src[r + (x == w - 1 ? x : x + 1)];
        tmp[r + x] = any ? a | b | c : a & b & c;
      }
    }
    for (var y = 0; y < h; y++) {
      final up = (y == 0 ? 0 : y - 1) * w;
      final mid = y * w;
      final down = (y == h - 1 ? y : y + 1) * w;
      for (var x = 0; x < w; x++) {
        final a = tmp[up + x];
        final b = tmp[mid + x];
        final c = tmp[down + x];
        out[mid + x] = any ? a | b | c : a & b & c;
      }
    }
    return out;
  }

  /// Keeps pixels with at least two set neighbours: an opening that removes
  /// single noisy pixels but not one-pixel-thin lines.
  static Uint8List _dropLonely(Uint8List src, int w, int h) {
    final out = Uint8List(w * h);
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        if (src[i] == 0) continue;
        final s =
            src[i - w - 1] +
            src[i - w] +
            src[i - w + 1] +
            src[i - 1] +
            src[i + 1] +
            src[i + w - 1] +
            src[i + w] +
            src[i + w + 1];
        if (s >= 2) out[i] = 1;
      }
    }
    return out;
  }

  /// Connected areas of [mask] (8 neighbours) by breadth-first search.
  static List<ChangeBlob> _label(Uint8List mask, Uint8List core, int w, int h) {
    final n = w * h;
    final seen = Uint8List(n);
    final queue = Int32List(n);
    final blobs = <ChangeBlob>[];
    for (var s = 0; s < n; s++) {
      if (mask[s] == 0 || seen[s] != 0) continue;
      var head = 0;
      var tail = 0;
      queue[tail++] = s;
      seen[s] = 1;
      var cores = 0;
      while (head < tail) {
        final i = queue[head++];
        cores += core[i];
        final x = i % w;
        final y = i ~/ w;
        final x0 = x == 0 ? 0 : -1;
        final x1 = x == w - 1 ? 0 : 1;
        final y0 = y == 0 ? 0 : -1;
        final y1 = y == h - 1 ? 0 : 1;
        for (var dy = y0; dy <= y1; dy++) {
          for (var dx = x0; dx <= x1; dx++) {
            final j = i + dy * w + dx;
            if (mask[j] != 0 && seen[j] == 0) {
              seen[j] = 1;
              queue[tail++] = j;
            }
          }
        }
      }
      blobs.add(ChangeBlob(queue.sublist(0, tail), cores));
    }
    return blobs;
  }
}

/// A connected changed area.
class ChangeBlob {
  /// Creates a blob from pixel indices (`y · width + x`).
  const ChangeBlob(this.pixels, this.corePixels);

  /// Indices of its pixels.
  final Int32List pixels;

  /// Number of its pixels above the high threshold.
  final int corePixels;
}

/// Threshold after Otsu for a 256-bin histogram: the value that splits the
/// pixels into two groups with the largest variance between the groups.
/// Pixels above it belong to the brighter group.
int otsuThreshold(Int32List hist) {
  var total = 0;
  var sum = 0.0;
  for (var v = 0; v < 256; v++) {
    total += hist[v];
    sum += v * hist[v];
  }
  var below = 0;
  var sumBelow = 0.0;
  var best = 0.0;
  var threshold = 0;
  for (var v = 0; v < 255; v++) {
    below += hist[v];
    if (below == 0) continue;
    final above = total - below;
    if (above == 0) break;
    sumBelow += v * hist[v];
    final m0 = sumBelow / below;
    final m1 = (sum - sumBelow) / above;
    final between = below * 1.0 * above * (m0 - m1) * (m0 - m1);
    if (between > best) {
      best = between;
      threshold = v;
    }
  }
  return threshold;
}
