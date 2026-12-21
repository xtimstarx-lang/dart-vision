import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../vision/gray_frame.dart';
import 'crop_rect.dart';

/// A camera frame with colour: brightness Y at full resolution and the
/// colour planes U (Cb) and V (Cr) at half resolution in both directions
/// (YUV 4:2:0), all packed without padding. Without [u] and [v] the frame
/// is gray.
class YuvFrame {
  /// Creates a frame.
  YuvFrame({required this.y, this.u, this.v}) {
    final n = chromaWidth * chromaHeight;
    if ((u == null) != (v == null) ||
        (u != null && (u!.length < n || v!.length < n))) {
      throw ArgumentError('U and V need $n bytes each');
    }
  }

  /// Brightness.
  final GrayFrame y;

  /// Blue difference, [chromaWidth] × [chromaHeight].
  final Uint8List? u;

  /// Red difference, [chromaWidth] × [chromaHeight].
  final Uint8List? v;

  /// Width of the colour planes.
  int get chromaWidth => (y.width + 1) ~/ 2;

  /// Height of the colour planes.
  int get chromaHeight => (y.height + 1) ~/ 2;

  /// Whether the frame has colour.
  bool get hasColor => u != null;

  /// The pixels of [crop]: three bytes (R, G, B) per pixel with colour,
  /// one byte otherwise.
  ///
  /// Conversion with the JPEG formulas (BT.601, full range):
  /// R = Y + 1.402 (V − 128), G = Y − 0.344 (U − 128) − 0.714 (V − 128),
  /// B = Y + 1.772 (U − 128), in fixed point with 8 fractional bits.
  Uint8List pixels(CropRect crop) {
    final yb = y.bytes;
    final u = this.u;
    final v = this.v;
    if (u == null || v == null) {
      final out = Uint8List(crop.width * crop.height);
      for (var r = 0; r < crop.height; r++) {
        final from = (crop.y + r) * y.stride + crop.x;
        out.setRange(r * crop.width, (r + 1) * crop.width, yb, from);
      }
      return out;
    }
    final out = Uint8List(crop.width * crop.height * 3);
    var o = 0;
    for (var r = 0; r < crop.height; r++) {
      final row = crop.y + r;
      final yRow = row * y.stride;
      final cRow = (row >> 1) * chromaWidth;
      for (var c = 0; c < crop.width; c++) {
        final col = crop.x + c;
        final luma = yb[yRow + col] << 8;
        final cb = u[cRow + (col >> 1)] - 128;
        final cr = v[cRow + (col >> 1)] - 128;
        out[o++] = _clamp((luma + 359 * cr + 128) >> 8);
        out[o++] = _clamp((luma - 88 * cb - 183 * cr + 128) >> 8);
        out[o++] = _clamp((luma + 454 * cb + 128) >> 8);
      }
    }
    return out;
  }

  /// [crop] as a JPEG file (colour if the frame has colour).
  Uint8List encodeJpeg(CropRect crop, {int quality = 90}) {
    var bytes = pixels(crop);
    if (!hasColor) {
      // The JPEG encoder of `image` reads R, G and B even from one-channel
      // images (G and B are 0 there), which tints gray pictures red. So
      // gray is written as three equal channels.
      final rgb = Uint8List(bytes.length * 3);
      for (var i = 0, j = 0; i < bytes.length; i++, j += 3) {
        final g = bytes[i];
        rgb[j] = g;
        rgb[j + 1] = g;
        rgb[j + 2] = g;
      }
      bytes = rgb;
    }
    final image = img.Image.fromBytes(
      width: crop.width,
      height: crop.height,
      bytes: bytes.buffer,
      numChannels: 3,
    );
    return img.encodeJpg(image, quality: quality);
  }

  static int _clamp(int v) => v < 0 ? 0 : (v > 255 ? 255 : v);
}

/// Copies one colour plane of a camera image into a packed array of
/// [width] × [height] bytes. [pixelStride] is 2 for interleaved planes
/// (Android's semi-planar layout, iOS NV12), [offset] picks U or V there.
Uint8List packChromaPlane(
  Uint8List bytes, {
  required int width,
  required int height,
  required int rowStride,
  int pixelStride = 1,
  int offset = 0,
}) {
  final out = Uint8List(width * height);
  for (var r = 0; r < height; r++) {
    final row = r * rowStride + offset;
    if (pixelStride == 1 && row + width <= bytes.length) {
      out.setRange(r * width, (r + 1) * width, bytes, row);
    } else {
      for (var c = 0; c < width; c++) {
        final i = row + c * pixelStride;
        // The last row of a plane may be shorter than rowStride suggests.
        out[r * width + c] = i < bytes.length ? bytes[i] : 128;
      }
    }
  }
  return out;
}
