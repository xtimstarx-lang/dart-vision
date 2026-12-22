import 'dart:typed_data';

/// An 8-bit grayscale image, e.g. the Y (luminance) plane of a camera frame.
///
/// Rows may be padded, as camera buffers often are: row `y` starts at byte
/// `y * stride`, so pixel (x, y) is `bytes[y * stride + x]`. Coordinates are
/// sensor coordinates; rotation for display happens only in the app.
class GrayFrame {
  /// Wraps [bytes] without copying. [stride] defaults to [width].
  GrayFrame({
    required this.width,
    required this.height,
    required this.bytes,
    int? stride,
    this.timestampMicros = 0,
  }) : stride = stride ?? width {
    if (width <= 0 || height <= 0) {
      throw ArgumentError('Frame size must be positive: ${width}x$height');
    }
    if (this.stride < width) {
      throw ArgumentError.value(stride, 'stride', 'smaller than width $width');
    }
    if (bytes.length < this.stride * (height - 1) + width) {
      throw ArgumentError(
        'Buffer of ${bytes.length} bytes is too small for '
        '${width}x$height with stride ${this.stride}',
      );
    }
  }

  /// A frame where every pixel has [value].
  factory GrayFrame.filled(
    int width,
    int height,
    int value, {
    int timestampMicros = 0,
  }) => GrayFrame(
    width: width,
    height: height,
    bytes: Uint8List(width * height)..fillRange(0, width * height, value),
    timestampMicros: timestampMicros,
  );

  /// Width in pixels.
  final int width;

  /// Height in pixels.
  final int height;

  /// Bytes from the start of one row to the start of the next (≥ [width]).
  final int stride;

  /// Pixel data, row by row.
  final Uint8List bytes;

  /// Capture time in microseconds (any monotonic clock).
  final int timestampMicros;

  /// Whether rows follow each other without padding.
  bool get isPacked => stride == width;

  /// Brightness 0–255 at (x, y).
  int pixel(int x, int y) => bytes[y * stride + x];

  /// The same frame with another timestamp (shares the pixel buffer).
  GrayFrame withTimestamp(int micros) => GrayFrame(
    width: width,
    height: height,
    bytes: bytes,
    stride: stride,
    timestampMicros: micros,
  );

  /// A copy without row padding (`stride == width`), or this frame if it is
  /// already packed and its buffer has no extra bytes.
  GrayFrame packed() {
    if (isPacked && bytes.length == width * height) return this;
    final out = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      out.setRange(y * width, (y + 1) * width, bytes, y * stride);
    }
    return GrayFrame(
      width: width,
      height: height,
      bytes: out,
      timestampMicros: timestampMicros,
    );
  }

  /// The mean of [frames] (packed, same size, at most 256): less noise than
  /// a single one. Keeps the timestamp of the last frame.
  static GrayFrame mean(List<GrayFrame> frames) {
    final n = frames.length;
    if (n == 1) return frames.single;
    final last = frames.last;
    final sum = Uint16List(last.width * last.height);
    for (final f in frames) {
      if (f.width != last.width || f.height != last.height || !f.isPacked) {
        throw ArgumentError('Frames must be packed and of the same size');
      }
      final b = f.bytes;
      for (var i = 0; i < sum.length; i++) {
        sum[i] += b[i];
      }
    }
    final out = Uint8List(sum.length);
    final half = n ~/ 2;
    for (var i = 0; i < out.length; i++) {
      out[i] = (sum[i] + half) ~/ n;
    }
    return GrayFrame(
      width: last.width,
      height: last.height,
      bytes: out,
      timestampMicros: last.timestampMicros,
    );
  }

  /// Shrinks the frame by an integer [factor]: every output pixel is the
  /// mean of a `factor × factor` block (box filter). This also averages out
  /// sensor noise. Rows and columns that do not fill a whole block are
  /// dropped.
  GrayFrame downscaled(int factor) {
    if (factor < 1) throw ArgumentError.value(factor, 'factor');
    if (factor == 1) return packed();
    final ow = width ~/ factor;
    final oh = height ~/ factor;
    if (ow == 0 || oh == 0) {
      throw ArgumentError('Factor $factor is too large for ${width}x$height');
    }
    final out = Uint8List(ow * oh);
    final sums = Uint32List(ow);
    final area = factor * factor;
    final half = area ~/ 2;
    for (var oy = 0; oy < oh; oy++) {
      sums.fillRange(0, ow, 0);
      for (var ky = 0; ky < factor; ky++) {
        var i = (oy * factor + ky) * stride;
        for (var ox = 0; ox < ow; ox++) {
          var s = 0;
          for (var kx = 0; kx < factor; kx++) {
            s += bytes[i++];
          }
          sums[ox] += s;
        }
      }
      final row = oy * ow;
      for (var ox = 0; ox < ow; ox++) {
        out[row + ox] = (sums[ox] + half) ~/ area;
      }
    }
    return GrayFrame(
      width: ow,
      height: oh,
      bytes: out,
      timestampMicros: timestampMicros,
    );
  }
}
