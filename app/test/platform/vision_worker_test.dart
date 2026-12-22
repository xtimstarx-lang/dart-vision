import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';
import 'package:dartvision_app/platform/camera_service.dart';
import 'package:dartvision_app/platform/frame_processor.dart';
import 'package:dartvision_app/platform/screen_wake.dart';
import 'package:dartvision_app/platform/vision_worker.dart';
import 'package:flutter_test/flutter_test.dart';

CameraFrame frame(int t, {int value = 90, int padding = 0}) {
  const w = 640;
  const h = 360;
  final stride = w + padding;
  return CameraFrame(
    width: w,
    height: h,
    bytesPerRow: stride,
    bytes: Uint8List(stride * h)..fillRange(0, stride * h, value),
    format: FramePixelFormat.luminance,
    timestampMicros: t,
  );
}

void main() {
  test(
    'the background isolate processes frames and drops while busy',
    () async {
      final worker = await VisionWorker.spawn(const VisionConfig());
      final results = <PipelineResult>[];
      final sub = worker.results.listen(results.add);

      expect(worker.trySubmit(frame(0, padding: 64)), isTrue);
      expect(worker.isBusy, isTrue);
      expect(worker.trySubmit(frame(1)), isFalse); // dropped, not queued
      await worker.results.first;
      expect(worker.isBusy, isFalse);

      expect(worker.trySubmit(frame(33333, value: 200)), isTrue);
      await worker.results.first;
      await Future<void>.delayed(Duration.zero);

      expect(results.map((r) => r.timestampMicros).take(2), [0, 33333]);
      expect(results.first.width, 640);
      expect(results.last.motion.isMoving, isFalse); // global change only
      expect(results.last.motion.shift, greaterThan(100));

      // With a region, a change outside it is not motion.
      worker.updateRegion(const [
        ImagePoint(0, 0),
        ImagePoint(320, 0),
        ImagePoint(320, 360),
        ImagePoint(0, 360),
      ]);
      final block = frame(66666, value: 200);
      for (var y = 100; y < 200; y++) {
        block.bytes.fillRange(y * 640 + 400, y * 640 + 560, 20);
      }
      expect(worker.trySubmit(block), isTrue);
      await worker.results.first;
      await Future<void>.delayed(Duration.zero);
      expect(results.last.motion.isMoving, isFalse);
      worker.updateRegion(null);
      expect(worker.trySubmit(frame(99999, value: 200)), isTrue);
      await worker.results.first;
      await Future<void>.delayed(Duration.zero);
      expect(results.last.motion.isMoving, isTrue); // the block went away

      worker.updateConfig(const VisionConfig(minDiffThreshold: 30));
      await sub.cancel();
      await worker.dispose();
      expect(worker.trySubmit(frame(133332)), isFalse);
      await worker.dispose(); // twice is fine
    },
  );

  test('the background isolate keeps and hands out the sequence', () async {
    final worker = await VisionWorker.spawn(const VisionConfig());
    expect(await worker.takeSequence(), isEmpty);
    worker.setKeepSequence(true);
    for (var i = 0; i < 3; i++) {
      expect(worker.trySubmit(frame(i * 33333)), isTrue);
      await worker.results.first;
    }
    final kept = await worker.takeSequence();
    expect(kept, hasLength(3));
    expect(kept.first.width, lessThan(640)); // shrunk
    expect(kept.map((f) => f.timestampMicros), [0, 33333, 66666]);
    worker.setKeepSequence(false);
    expect(await worker.takeSequence(), isEmpty);

    // A request still open when the worker stops gets an empty answer.
    final pending = worker.takeSequence();
    await worker.dispose();
    expect(await pending, isEmpty);
    expect(await worker.takeSequence(), isEmpty);
  });

  test('the background isolate finds darts and follows orders', () async {
    // SYNTHETIC pictures of a board.
    final play = SyntheticPlay(SyntheticBoard(SyntheticCamera.placed()));
    final worker = await VisionWorker.spawn(const VisionConfig());
    addTearDown(worker.dispose);
    Future<List<PipelineResult>> film(Iterable<GrayFrame> frames) async {
      final results = <PipelineResult>[];
      for (final f in frames) {
        final result = worker.results.first;
        final taken = worker.trySubmit(
          CameraFrame(
            width: f.width,
            height: f.height,
            bytesPerRow: f.stride,
            bytes: f.bytes,
            format: FramePixelFormat.luminance,
            timestampMicros: f.timestampMicros,
          ),
        );
        expect(taken, isTrue);
        results.add(await result);
      }
      return results;
    }

    expect((await film(play.quiet(0.2))).last.phase, isNull);
    worker
      ..control(StartDetection(play.board.calibration))
      ..control(const KeepSnapshots(true));
    expect((await film(play.quiet(1))).last.phase, TurnPhase.waiting);

    final results = await film([
      ...play.throwDart(SyntheticDart(BoardPoint.polar(103, 1))),
      ...play.quiet(0.8),
    ]);
    final found = results.expand((r) => r.events).single as DartsFound;
    expect(found.darts.single.field.label, 'T20');
    expect(results.last.dartsInTurn, 1);
    final snapshot = results.map((r) => r.snapshot).nonNulls.single;
    expect(snapshot.analysis.darts, hasLength(1));

    worker.control(const SyncDarts(2));
    expect((await film(play.quiet(0.1))).last.dartsInTurn, 2);
    worker.control(const EndDetectedTurn());
    expect((await film(play.quiet(0.1))).last.phase, TurnPhase.turnComplete);
    worker.control(const ResumePipeline());
    expect((await film(play.quiet(0.1))).last.phase, TurnPhase.turnComplete);
    worker.control(const StopDetection());
    expect((await film(play.quiet(0.1))).last.phase, isNull);
  });

  test('BGRA frames are converted to brightness', () {
    final bgra = Uint8List.fromList([0, 0, 255, 255, 255, 255, 255, 255]);
    final g = grayFromCameraFrame(
      CameraFrame(
        width: 2,
        height: 1,
        bytesPerRow: 8,
        bytes: bgra,
        format: FramePixelFormat.bgra,
        timestampMicros: 5,
      ),
    );
    expect(g.bytes, [77, 255]);
    expect(g.timestampMicros, 5);
  });

  test('inline processor', () async {
    final p = InlineFrameProcessor(const VisionConfig());
    final results = <PipelineResult>[];
    p.results.listen(results.add);
    p.setKeepSequence(true);
    p.trySubmit(frame(0));
    p.updateConfig(const VisionConfig(minDiffThreshold: 9));
    p.trySubmit(frame(1));
    expect(results.last.motion.threshold, 9);
    expect(await p.takeSequence(), hasLength(2));
    await p.dispose();
  });

  test('screen wake lock is counted', () async {
    final calls = <bool>[];
    final wake = ScreenWake((on) async => calls.add(on));
    wake
      ..acquire()
      ..acquire()
      ..release();
    expect(calls, [true]);
    wake
      ..release()
      ..release(); // extra release is ignored
    expect(calls, [true, false]);
    expect(wake.users, 0);

    final failing = ScreenWake((on) async => throw StateError('no plugin'));
    failing.acquire(); // must not throw
    await Future<void>.delayed(Duration.zero);
    expect(appLog.records.last.message, contains('Bildschirm-Sperre'));
  });
}
