import 'dart:typed_data';

import 'gray_frame.dart';

/// Copies the luminance (Y) plane of a YUV camera frame into a packed
/// [GrayFrame]. The Y plane already is a grayscale image; only the row
/// padding ([bytesPerRow] > [width]) is removed. The copy is needed anyway
/// because the camera reuses its buffers.
GrayFrame grayFromLuminancePlane({
  required Uint8List bytes,
  required int width,
  required int height,
  required int bytesPerRow,
  int timestampMicros = 0,
}) {
  final frame = GrayFrame(
    width: width,
    height: height,
    bytes: bytes,
    stride: bytesPerRow,
    timestampMicros: timestampMicros,
  );
  final packed = frame.packed();
  // packed() returns the frame itself when nothing needs to change; copy
  // anyway so the result never aliases the camera buffer.
  return identical(packed, frame)
      ? GrayFrame(
          width: width,
          height: height,
          bytes: Uint8List.fromList(bytes),
          timestampMicros: timestampMicros,
        )
      : packed;
}

/// Converts a BGRA frame (4 bytes per pixel, as some iOS formats deliver)
/// to grayscale with integer arithmetic:
/// `Y = (77·R + 150·G + 29·B + 128) / 256`, which approximates
/// `0.299·R + 0.587·G + 0.114·B` (ITU-R BT.601) without floating point.
GrayFrame grayFromBgra({
  required Uint8List bytes,
  required int width,
  required int height,
  required int bytesPerRow,
  int timestampMicros = 0,
}) {
  if (bytesPerRow < width * 4 || bytes.length < bytesPerRow * (height - 1)) {
    throw ArgumentError('BGRA buffer does not match ${width}x$height');
  }
  final out = Uint8List(width * height);
  var o = 0;
  for (var y = 0; y < height; y++) {
    var i = y * bytesPerRow;
    for (var x = 0; x < width; x++) {
      final b = bytes[i];
      final g = bytes[i + 1];
      final r = bytes[i + 2];
      out[o++] = (77 * r + 150 * g + 29 * b + 128) >> 8;
      i += 4;
    }
  }
  return GrayFrame(
    width: width,
    height: height,
    bytes: out,
    timestampMicros: timestampMicros,
  );
}
