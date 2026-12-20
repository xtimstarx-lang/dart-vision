import 'dart:math' as math;

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

void main() {
  test('polar coordinates: clockwise from 12 o\'clock', () {
    final right = BoardPoint.polar(100, 90);
    expect(right.x, closeTo(100, 1e-9));
    expect(right.y, closeTo(0, 1e-9));
    expect(BoardPoint.polar(100, 180).y, closeTo(-100, 1e-9));
  });

  test('radius and angle round-trip', () {
    for (var a = 0.0; a < 360; a += 12.5) {
      final p = BoardPoint.polar(42, a);
      expect(p.radius, closeTo(42, 1e-9));
      expect(p.angleDegrees, closeTo(a, 1e-9));
    }
  });

  test('angle is always in [0, 360)', () {
    expect(const BoardPoint(-1e-12, 1).angleDegrees, lessThan(360));
    expect(BoardPoint.origin.angleDegrees, 0);
  });

  test('distance, equality and text', () {
    const a = BoardPoint(3, 4);
    expect(a.distanceTo(BoardPoint.origin), 5);
    expect(a, const BoardPoint(3, 4));
    expect(a.hashCode, const BoardPoint(3, 4).hashCode);
    expect(a, isNot(const BoardPoint(4, 3)));
    expect(a.toString(), 'BoardPoint(3.00, 4.00)');
    expect(BoardPoint.polar(1, 45).x, closeTo(math.sqrt1_2, 1e-12));
  });
}
