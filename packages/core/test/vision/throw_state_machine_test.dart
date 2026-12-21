import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

/// A SYNTHETIC motion time series at 30 fps: [moving] lists the frame
/// ranges (start inclusive, end exclusive) in which something moves.
List<MotionSample> series(int frames, List<(int, int)> moving) => [
  for (var i = 0; i < frames; i++)
    MotionSample(
      timestampMicros: i * 33333,
      motion: moving.any((r) => i >= r.$1 && i < r.$2) ? 0.02 + i / 1e4 : 0,
      threshold: 6,
      noise: 1,
      shift: 0,
      isMoving: moving.any((r) => i >= r.$1 && i < r.$2),
    ),
];

List<ThrowSignal> run(ThrowStateMachine m, List<MotionSample> samples) => [
  for (final s in samples) ?m.update(s),
];

void main() {
  test('a normal throw: short motion, then still', () {
    final m = ThrowStateMachine();
    final signals = run(m, series(60, [(10, 14)]));
    expect(signals, hasLength(2));
    expect(signals[0], isA<MotionStarted>());
    expect(signals[0].timestampMicros, 10 * 33333);
    final settled = signals[1] as MotionSettled;
    expect(settled.startMicros, 10 * 33333);
    expect(settled.endMicros, 13 * 33333);
    expect(settled.durationMicros, 3 * 33333);
    expect(settled.long, isFalse);
    expect(settled.peakMotion, closeTo(0.0213, 1e-9));
    // Still for at least 400 ms after the last moving frame (frame 13).
    expect(
      settled.timestampMicros - settled.endMicros,
      greaterThanOrEqualTo(400000),
    );
    expect(settled.timestampMicros, 26 * 33333);
    expect(m.phase, ThrowPhase.waiting);
  });

  test('a hand in the picture and pulling darts are long motions', () {
    final signals = run(ThrowStateMachine(), series(150, [(10, 80)]));
    expect((signals.last as MotionSettled).long, isTrue);
  });

  test('a bounce-out is a short motion like a throw (M6 sees no change)', () {
    final signals = run(ThrowStateMachine(), series(60, [(10, 12)]));
    expect(signals.whereType<MotionSettled>(), hasLength(1));
  });

  test('two darts thrown quickly merge, with a pause they do not', () {
    // 200 ms pause: one event.
    final quick = run(ThrowStateMachine(), series(80, [(10, 14), (20, 24)]));
    expect(quick.whereType<MotionStarted>(), hasLength(1));
    expect(quick.whereType<MotionSettled>(), hasLength(1));
    // 600 ms pause: two events.
    final slow = run(ThrowStateMachine(), series(100, [(10, 14), (32, 36)]));
    expect(slow.whereType<MotionSettled>(), hasLength(2));
  });

  test('ending by hand returns to waiting without a signal', () {
    final m = ThrowStateMachine();
    final samples = series(60, [(10, 40)]);
    run(m, samples.sublist(0, 20));
    expect(m.phase, ThrowPhase.moving);
    m.reset();
    expect(m.phase, ThrowPhase.waiting);
    // Still moving after the reset: a new motion starts.
    final after = run(m, samples.sublist(20));
    expect(after.first, isA<MotionStarted>());
    expect(after.whereType<MotionSettled>(), hasLength(1));
  });

  test('settling time comes from the config', () {
    final m = ThrowStateMachine(const VisionConfig(settleMicros: 100000));
    final signals = run(m, series(30, [(5, 7)]));
    expect(signals.last.timestampMicros, 10 * 33333);
    expect(m.config.settleMicros, 100000);
  });
}
