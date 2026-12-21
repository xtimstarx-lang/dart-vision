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
}
