import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

void main() {
  test('pixels are addressed through the stride', () {
    // 3x2 image with one padding byte per row (stride 4).
    final f = GrayFrame(
      width: 3,
      height: 2,
      stride: 4,
      bytes: Uint8List.fromList([1, 2, 3, 99, 4, 5, 6]),
    );
    expect(f.pixel(0, 1), 4);
    expect(f.pixel(2, 1), 6);
    expect(f.isPacked, isFalse);
    final p = f.packed();
    expect(p.bytes, [1, 2, 3, 4, 5, 6]);
    expect(p.isPacked, isTrue);
  });

  test('packed returns the same frame when nothing changes', () {
    final f = GrayFrame.filled(4, 2, 7, timestampMicros: 5);
    expect(identical(f.packed(), f), isTrue);
    expect(f.withTimestamp(9).timestampMicros, 9);
    expect(f.withTimestamp(9).bytes, same(f.bytes));
  });

  test('downscaling averages blocks and drops partial ones', () {
    // 5x4, factor 2 → 2x2; the last column is dropped.
    final f = GrayFrame(
      width: 5,
      height: 4,
      bytes: Uint8List.fromList([
        0, 2, 10, 10, 255, //
        2, 4, 10, 11, 255,
        100, 100, 0, 0, 255,
        100, 101, 0, 1, 255,
      ]),
      timestampMicros: 42,
    );
    final d = f.downscaled(2);
    expect([d.width, d.height], [2, 2]);
    expect(d.bytes, [
      2,
      10,
      100,
      0,
    ]); // (0+2+2+4)/4=2, 41/4≈10, 401/4≈100, 1/4≈0
    expect(d.timestampMicros, 42);
    expect(f.downscaled(1).bytes, f.packed().bytes);
  });

  test('downscaling respects the stride', () {
    final f = GrayFrame(
      width: 2,
      height: 2,
      stride: 3,
      bytes: Uint8List.fromList([10, 20, 255, 30, 40, 255]),
    );
    expect(f.downscaled(2).bytes, [25]);
  });

  test('invalid frames are rejected', () {
    expect(
      () => GrayFrame(width: 0, height: 1, bytes: Uint8List(1)),
      throwsArgumentError,
    );
    expect(
      () => GrayFrame(width: 4, height: 1, stride: 3, bytes: Uint8List(4)),
      throwsArgumentError,
    );
    expect(
      () => GrayFrame(width: 4, height: 2, bytes: Uint8List(7)),
      throwsArgumentError,
    );
    final f = GrayFrame.filled(4, 4, 0);
    expect(() => f.downscaled(0), throwsArgumentError);
    expect(() => f.downscaled(5), throwsArgumentError);
  });
}
