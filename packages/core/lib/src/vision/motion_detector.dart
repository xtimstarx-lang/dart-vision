import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'gray_frame.dart';
import 'image_ops.dart';
import 'vision_config.dart';

/// Result of [MotionDetector.update] for one frame.
class MotionSample {
  /// Creates a sample.
  const MotionSample({
    required this.timestampMicros,
    required this.motion,
    required this.threshold,
    required this.noise,
    required this.shift,
    required this.isMoving,
  });

  /// Capture time of the frame.
  final int timestampMicros;

  /// Share (0–1) of the measured pixels whose brightness changed by more
  /// than [threshold] since the previous frame (after removing [shift]).
  final double motion;

  /// Brightness difference (0–255) above which a pixel counted as changed.
  final int threshold;

  /// Median absolute deviation (MAD) of the brightness differences: a
  /// robust measure of the sensor noise, because in most frames most pixels
  /// do not move.
  final int noise;

  /// Median brightness difference (−255…255). Not 0 when the whole picture
  /// got brighter or darker, e.g. through auto exposure; this global change
  /// is not counted as motion.
  final int shift;

  /// Whether [motion] reached [VisionConfig.motionFraction].
  final bool isMoving;
}

/// Measures how much of the picture changes from one frame to the next.
///
/// Steps per frame:
/// 1. shrink to about [VisionConfig.motionWidth] pixels wide (box filter),
/// 2. 3×3 box blur against pixel noise,
/// 3. difference d to the previous (blurred) frame, as a histogram,
/// 4. robust noise estimate: m = median(d), MAD = median(|d − m|),
///    σ ≈ 1.4826 · MAD (for normally distributed noise),
/// 5. threshold T = max(minimum, k · σ), smoothed over the quiet frames of
///    the last seconds,
/// 6. motion = share of pixels with |d − m| > T, optionally only inside a
///    mask (the board). Subtracting m means a global brightness change
///    (auto exposure, a cloud) is not mistaken for motion.
///
/// With k = 4, pure sensor noise exceeds T in well under 0.1 % of the
/// pixels, whatever the noise level.
///
/// Buffers are reused between frames; no allocation per pixel.
class MotionDetector {
  /// Creates a detector.
  MotionDetector([this.config = const VisionConfig()]);

  /// Current settings; may be changed at any time.
  VisionConfig config;

  Uint8List? _mask;
  GrayFrame? _lastShrunk;
  Uint8List? _current;
  Uint8List? _previous;
  Uint16List? _scratch;
  int _width = 0;
  int _height = 0;
  final Int32List _hist = Int32List(511);
  final Int32List _devHist = Int32List(511);
  final Queue<(int, int)> _quietThresholds = Queue();

  /// Width of the frames the motion is measured on (0 before the first).
  int get width => _width;

  /// Height of the frames the motion is measured on (0 before the first).
  int get height => _height;

  /// The last frame after shrinking, before smoothing (its own buffer).
  GrayFrame? get lastShrunk => _lastShrunk;

  /// Shrink factor used for frames [frameWidth] pixels wide.
  int factorFor(int frameWidth) =>
      math.max(1, (frameWidth / config.motionWidth).ceil());

  /// Restricts the measurement to pixels where [mask] is not 0. The mask is
  /// in the shrunk resolution ([width] × [height]); `null` measures the
  /// whole frame.
  set mask(Uint8List? mask) => _mask = mask;

  /// Forgets the previous frame and the noise history.
  void reset() {
    _previous = null;
    _quietThresholds.clear();
  }

  /// Processes the next frame.
  MotionSample update(GrayFrame frame) {
    final factor = factorFor(frame.width);
    var small = frame.downscaled(factor);
    if (identical(small.bytes, frame.bytes)) {
      // Not shrunk: copy, the caller may reuse the frame's buffer.
      small = GrayFrame(
        width: small.width,
        height: small.height,
        bytes: Uint8List.fromList(small.bytes),
        timestampMicros: small.timestampMicros,
      );
    }
    _lastShrunk = small;
    final n = small.width * small.height;
    if (small.width != _width || small.height != _height) {
      _width = small.width;
      _height = small.height;
      _current = Uint8List(n);
      _previous = null;
      _scratch = Uint16List(n);
      _quietThresholds.clear();
    }
    final current = _current!;
    boxBlur3x3(small.bytes, current, _width, _height, scratch: _scratch);

    final previous = _previous;
    if (previous == null) {
      _previous = Uint8List.fromList(current);
      return MotionSample(
        timestampMicros: frame.timestampMicros,
        motion: 0,
        threshold: config.minDiffThreshold,
        noise: 0,
        shift: 0,
        isMoving: false,
      );
    }

    final mask = _mask;
    if (mask != null && mask.length != n) {
      throw StateError(
        'Mask has ${mask.length} entries, frame has $n (${_width}x$_height)',
      );
    }
    // Histogram of the signed differences d = current − previous, stored
    // at index d + 255.
    _hist.fillRange(0, 511, 0);
    var count = 0;
    for (var i = 0; i < n; i++) {
      if (mask != null && mask[i] == 0) continue;
      _hist[current[i] - previous[i] + 255]++;
      count++;
    }

    final shift = _medianOf(_hist, count) - 255;
    _devHist.fillRange(0, 511, 0);
    for (var v = 0; v < 511; v++) {
      final c = _hist[v];
      if (c != 0) _devHist[(v - 255 - shift).abs()] += c;
    }
    final mad = _medianOf(_devHist, count);
    final frameThreshold = math.max(
      config.minDiffThreshold,
      (config.noiseFactor * 1.4826 * mad).round(),
    );

    final t = frame.timestampMicros;
    while (_quietThresholds.isNotEmpty &&
        _quietThresholds.first.$1 < t - config.thresholdWindowMicros) {
      _quietThresholds.removeFirst();
    }
    final threshold = _quietThresholds.isEmpty
        ? frameThreshold
        : math.max(config.minDiffThreshold, _medianThreshold());

    var changed = 0;
    for (var v = threshold + 1; v < 511; v++) {
      changed += _devHist[v];
    }
    final motion = count == 0 ? 0.0 : changed / count;
    final isMoving = motion >= config.motionFraction;
    if (!isMoving) _quietThresholds.addLast((t, frameThreshold));

    // The current frame becomes the previous one; reuse the old buffer.
    _previous = current;
    _current = previous;

    return MotionSample(
      timestampMicros: t,
      motion: motion,
      threshold: threshold,
      noise: mad,
      shift: shift,
      isMoving: isMoving,
    );
  }

  int _medianThreshold() {
    final values = [for (final e in _quietThresholds) e.$2]..sort();
    return values[values.length ~/ 2];
  }

  /// Median value of a histogram over [count] samples (lower median).
  static int _medianOf(Int32List hist, int count) {
    if (count == 0) return 0;
    final half = (count + 1) ~/ 2;
    var seen = 0;
    for (var v = 0; v < hist.length; v++) {
      seen += hist[v];
      if (seen >= half) return v;
    }
    return hist.length - 1;
  }
}
