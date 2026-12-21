import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

import 'synthetic.dart';

void main() {
  test('the pipeline keeps the shrunk frames of the last seconds', () {
    final scene = SyntheticScene(width: 1280, height: 720);
    final p = VisionPipeline(
      config: const VisionConfig(sequenceMicros: 100000),
    );
    expect(p.keepSequence, isFalse);
    p.process(scene.frame());
    expect(p.takeSequence(), isEmpty);
    p.keepSequence = true;
    for (var i = 1; i <= 6; i++) {
      p.process(scene.frame(timestampMicros: at30fps(i)));
    }
    final seq = p.takeSequence();
    // 100 ms at 30 fps: the frames from 66.7 ms to 200 ms.
    expect(seq.map((f) => f.timestampMicros), [
      for (var i = 3; i <= 6; i++) at30fps(i),
    ]);
    expect([seq.first.width, seq.first.height], [320, 180]);
    p.reset();
    expect(p.takeSequence(), isEmpty);
    p
      ..process(scene.frame(timestampMicros: at30fps(7)))
      ..keepSequence = false;
    expect(p.takeSequence(), isEmpty);
  });

  test('small frames are copied, not shared with the caller', () {
    final scene = SyntheticScene(width: 320, height: 180);
    final p = VisionPipeline()..keepSequence = true;
    final frame = scene.frame();
    p.process(frame);
    expect(identical(p.takeSequence().single.bytes, frame.bytes), isFalse);
    expect(p.motionDetector.lastShrunk, isNotNull);
  });
}
