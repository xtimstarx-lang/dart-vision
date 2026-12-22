import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

import 'synthetic.dart';

void main() {
  test('frames are shrunk to about the configured width', () {
    final d = MotionDetector();
    expect(d.factorFor(1280), 4);
    expect(d.factorFor(1920), 6);
    expect(d.factorFor(320), 1);
    expect(d.factorFor(100), 1);
    d.update(SyntheticScene(width: 1280, height: 720).frame());
    expect([d.width, d.height], [320, 180]);
  });

  test('the first frame reports no motion', () {
    final s = MotionDetector().update(SyntheticScene().frame());
    expect(s.motion, 0);
    expect(s.isMoving, isFalse);
  });

  for (final sigma in [1.0, 3.0, 8.0, 40.0]) {
    test('sensor noise (sigma $sigma) is not motion', () {
      final scene = SyntheticScene(noiseSigma: sigma);
      final d = MotionDetector();
      for (var i = 0; i < 60; i++) {
        final s = d.update(scene.frame(timestampMicros: at30fps(i)));
        expect(s.isMoving, isFalse, reason: 'frame $i, motion ${s.motion}');
      }
    });
  }

  test('the threshold rises with the noise', () {
    int lastThreshold(double sigma) {
      final scene = SyntheticScene(noiseSigma: sigma);
      final d = MotionDetector();
      late MotionSample s;
      for (var i = 0; i < 30; i++) {
        s = d.update(scene.frame(timestampMicros: at30fps(i)));
      }
      return s.threshold;
    }

    expect(lastThreshold(1), const VisionConfig().minDiffThreshold);
    expect(lastThreshold(40), greaterThan(lastThreshold(1)));
  });

  test('a moving object is detected, a still one is not', () {
    final scene = SyntheticScene();
    final d = MotionDetector();
    final samples = <MotionSample>[];
    for (var i = 0; i < 40; i++) {
      // Frames 10–19: a 40x20 bright block moves 12 px per frame.
      // From frame 20 on it stays where it stopped.
      final x = i < 10 ? null : 100 + 12 * (i < 20 ? i - 10 : 9);
      samples.add(
        d.update(
          scene.frame(
            timestampMicros: at30fps(i),
            rects: [if (x != null) (x, 150, 40, 20, 220)],
          ),
        ),
      );
    }
    expect(samples.sublist(1, 10).any((s) => s.isMoving), isFalse);
    expect(samples.sublist(10, 20).every((s) => s.isMoving), isTrue);
    expect(samples.sublist(21).any((s) => s.isMoving), isFalse);
  });

  test('a global brightness change is not motion', () {
    final dark = SyntheticScene(background: 100, seed: 3);
    final bright = SyntheticScene(background: 130, seed: 4);
    final d = MotionDetector()..update(dark.frame());
    final s = d.update(bright.frame(timestampMicros: at30fps(1)));
    expect(s.shift, inInclusiveRange(28, 32));
    expect(s.isMoving, isFalse);
  });

  test('motion outside the mask is ignored', () {
    final scene = SyntheticScene();
    final d = MotionDetector()..update(scene.frame());
    // Shrunk frame is 320x180; the mask covers only the left half.
    d.mask = ellipseMask(320, 180, cx: 80, cy: 90, rx: 70, ry: 80);
    final outside = d.update(
      scene.frame(
        timestampMicros: at30fps(1),
        rects: [(500, 100, 80, 80, 250)],
      ),
    );
    expect(outside.isMoving, isFalse);
    final inside = d.update(
      scene.frame(
        timestampMicros: at30fps(2),
        rects: [(120, 150, 80, 80, 250)],
      ),
    );
    expect(inside.isMoving, isTrue);
  });

  test('a mask of the wrong size is an error', () {
    final scene = SyntheticScene();
    final d = MotionDetector()..update(scene.frame());
    d.mask = ellipseMask(10, 10, cx: 5, cy: 5, rx: 4, ry: 4);
    expect(() => d.update(scene.frame()), throwsStateError);
  });

  test('a change of resolution starts over', () {
    final d = MotionDetector()..update(SyntheticScene().frame());
    final s = d.update(SyntheticScene(width: 1280, height: 720).frame());
    expect(s.motion, 0);
    expect(d.width, 320);
  });

  test('reset forgets the previous frame', () {
    final scene = SyntheticScene();
    final d = MotionDetector()..update(scene.frame());
    d.reset();
    final s = d.update(scene.frame(rects: [(0, 0, 300, 300, 255)]));
    expect(s.motion, 0);
  });

  test('config round trip', () {
    const c = VisionConfig(
      motionWidth: 240,
      minDiffThreshold: 9,
      noiseFactor: 3.5,
      thresholdWindowMicros: 1000,
      motionFraction: 0.01,
      hFovDegrees: 70,
      minChangeThreshold: 9,
      changeNoiseFactor: 6,
      shiftTolerancePx: 0.8,
      largeChangeFraction: 0.2,
      maxBlobMm2: 8000,
      minDartSupport: 0.7,
      maxTiltDegrees: 30,
      minElongation: 2.5,
      minConfidence: 0.7,
      tipSigmaMm: 2,
      stillFrames: 5,
      referenceIntervalMicros: 400000,
      referenceWeight: 0.2,
      maxCameraShiftPx: 3,
      occludedRetryMicros: 900000,
      occludedMovedMicros: 7000000,
    );
    expect(VisionConfig.fromJson(c.toJson()), c);
    expect(VisionConfig.fromJson(const {}), const VisionConfig());
    expect(c.copyWith(minDiffThreshold: 4).minDiffThreshold, 4);
    expect(c.copyWith(), c);
    expect(c.hashCode, VisionConfig.fromJson(c.toJson()).hashCode);
  });
}
