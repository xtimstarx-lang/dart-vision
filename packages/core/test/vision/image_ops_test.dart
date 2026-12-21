import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

void main() {
  test('a uniform image stays unchanged', () {
    final src = Uint8List(12)..fillRange(0, 12, 80);
    final dst = Uint8List(12);
    boxBlur3x3(src, dst, 4, 3);
    expect(dst, everyElement(80));
  });

  test('a single bright pixel spreads over its 3x3 neighbourhood', () {
    final src = Uint8List(25);
    src[12] = 90; // centre of 5x5
    final dst = Uint8List(25);
    boxBlur3x3(src, dst, 5, 5, scratch: Uint16List(25));
    for (var y = 0; y < 5; y++) {
      for (var x = 0; x < 5; x++) {
        final inside = (x - 2).abs() <= 1 && (y - 2).abs() <= 1;
        expect(dst[y * 5 + x], inside ? 10 : 0, reason: '($x, $y)');
      }
    }
  });

  test('edges repeat the border pixels', () {
    // 3x1 row: 0, 0, 90 → right pixel sees 0, 90, 90 in each of 3 rows.
    final src = Uint8List.fromList([0, 0, 90]);
    final dst = Uint8List(3);
    boxBlur3x3(src, dst, 3, 1);
    expect(dst, [0, 30, 60]);
    final one = Uint8List(1);
    boxBlur3x3(Uint8List.fromList([50]), one, 1, 1);
    expect(one, [50]);
  });

  test('bad arguments are rejected', () {
    final b = Uint8List(4);
    expect(() => boxBlur3x3(b, b, 2, 2), throwsArgumentError);
    expect(() => boxBlur3x3(b, Uint8List(3), 2, 2), throwsArgumentError);
  });

  test('ellipse mask', () {
    final m = ellipseMask(10, 6, cx: 5, cy: 3, rx: 5, ry: 3);
    expect(m[3 * 10 + 5], 1); // centre
    expect(m[0], 0); // corner
    expect(m.where((v) => v == 1).length, inInclusiveRange(40, 50)); // π·5·3≈47
    expect(ellipseMask(4, 4, cx: 2, cy: 2, rx: 0, ry: 1), everyElement(0));
  });
}
