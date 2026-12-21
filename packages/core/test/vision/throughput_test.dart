import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

void main() {
  test('rate meter counts frames per second in its window', () {
    final m = RateMeter(windowMicros: 1000000);
    expect(m.perSecond, 0);
    for (var i = 0; i <= 60; i++) {
      m.tick(i * 33333); // 30 fps for 2 s
    }
    expect(m.perSecond, closeTo(30, 0.1));
    expect(m.total, 61);
    m.reset();
    expect(m.total, 0);
    expect(m.perSecond, 0);
  });

  test('duration statistics', () {
    final s = DurationStats(capacity: 100);
    expect([s.mean, s.p95, s.max], [0, 0, 0]);
    for (var i = 1; i <= 200; i++) {
      s.add(i);
    }
    expect(s.count, 100); // only 101..200 kept
    expect(s.mean, 150.5);
    expect(s.p95, 195);
    expect(s.max, 200);
    s.reset();
    expect(s.count, 0);
  });
}
