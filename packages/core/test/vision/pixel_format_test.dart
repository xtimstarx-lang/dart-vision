import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

void main() {
  test('Y plane: padding is removed and the buffer is copied', () {
    final camera = Uint8List.fromList([1, 2, 0, 0, 3, 4, 0, 0]);
    final f = grayFromLuminancePlane(
      bytes: camera,
      width: 2,
      height: 2,
      bytesPerRow: 4,
      timestampMicros: 7,
    );
    expect(f.bytes, [1, 2, 3, 4]);
    expect(f.timestampMicros, 7);
    camera[0] = 200; // the camera reuses its buffer
    expect(f.pixel(0, 0), 1);
  });

  test('Y plane without padding is still copied', () {
    final camera = Uint8List.fromList([5, 6, 7, 8]);
    final f = grayFromLuminancePlane(
      bytes: camera,
      width: 2,
      height: 2,
      bytesPerRow: 2,
    );
    camera[0] = 0;
    expect(f.bytes, [5, 6, 7, 8]);
  });

  test('BGRA is converted with BT.601 weights', () {
    // One row: white, red, green, blue, black (B, G, R, A each), stride 24.
    final bgra = Uint8List.fromList([
      255, 255, 255, 255, //
      0, 0, 255, 255,
      0, 255, 0, 255,
      255, 0, 0, 255,
      0, 0, 0, 255,
      9, 9, 9, 9, // padding
    ]);
    final f = grayFromBgra(bytes: bgra, width: 5, height: 1, bytesPerRow: 24);
    // 0.299·255 ≈ 76, 0.587·255 ≈ 150, 0.114·255 ≈ 29 (integer rounding).
    expect(f.bytes, [255, 77, 149, 29, 0]);
    expect(
      () => grayFromBgra(bytes: bgra, width: 7, height: 1, bytesPerRow: 24),
      throwsArgumentError,
    );
  });
}
