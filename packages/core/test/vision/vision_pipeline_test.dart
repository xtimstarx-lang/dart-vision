import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

import 'synthetic.dart';

void main() {
  test('pipeline reports motion and its own processing time', () {
    final scene = SyntheticScene(width: 1280, height: 720);
    final p = VisionPipeline();
    final first = p.process(scene.frame());
    expect(first.motion.isMoving, isFalse);
    expect([first.width, first.height], [1280, 720]);
    final moved = p.process(
      scene.frame(timestampMicros: 33333, rects: [(400, 300, 200, 100, 250)]),
    );
    expect(moved.motion.isMoving, isTrue);
    expect(moved.timestampMicros, 33333);
    expect(moved.processingMicros, greaterThan(0));
  });

  test('config changes reach the motion detector, reset clears it', () {
    final p = VisionPipeline();
    p.config = const VisionConfig(minDiffThreshold: 30);
    expect(p.motionDetector.config.minDiffThreshold, 30);
    expect(p.config.minDiffThreshold, 30);
    final scene = SyntheticScene();
    p.process(scene.frame());
    p.reset();
    expect(
      p.process(scene.frame(rects: [(0, 0, 640, 360, 0)])).motion.motion,
      0,
    );
  });

  test('motion only counts inside the region', () {
    final scene = SyntheticScene(width: 1280, height: 720);
    // Left half of the frame.
    const left = [
      ImagePoint(0, 0),
      ImagePoint(640, 0),
      ImagePoint(640, 720),
      ImagePoint(0, 720),
    ];
    final p = VisionPipeline()..region = left;
    expect(p.region, left);
    p.process(scene.frame());
    final outside = p.process(
      scene.frame(timestampMicros: 33333, rects: [(900, 300, 200, 100, 250)]),
    );
    expect(outside.motion.isMoving, isFalse);
    final inside = p.process(
      scene.frame(timestampMicros: 66666, rects: [(200, 300, 200, 100, 250)]),
    );
    expect(inside.motion.isMoving, isTrue);

    // A smaller motion resolution rebuilds the mask; no region measures all.
    p
      ..config = const VisionConfig(motionWidth: 160)
      ..reset();
    p.process(scene.frame(timestampMicros: 99999));
    expect(
      p
          .process(
            scene.frame(
              timestampMicros: 133332,
              rects: [(900, 300, 200, 100, 250)],
            ),
          )
          .motion
          .isMoving,
      isFalse,
    );
    // Without a region, the block disappearing on the right counts.
    p.region = null;
    expect(p.region, isNull);
    expect(
      p.process(scene.frame(timestampMicros: 166665)).motion.isMoving,
      isTrue,
    );
  });
}
