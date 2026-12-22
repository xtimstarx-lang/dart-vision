import 'dart:async';

import 'package:dart_vision_core/dart_vision_core.dart';

import 'camera_service.dart';

/// Turns a camera frame into a [GrayFrame]. Must run while the frame's
/// bytes are valid; a luminance frame is wrapped without copying.
GrayFrame grayFromCameraFrame(CameraFrame f) => switch (f.format) {
  FramePixelFormat.luminance => GrayFrame(
    width: f.width,
    height: f.height,
    bytes: f.bytes,
    stride: f.bytesPerRow,
    timestampMicros: f.timestampMicros,
  ),
  FramePixelFormat.bgra => grayFromBgra(
    bytes: f.bytes,
    width: f.width,
    height: f.height,
    bytesPerRow: f.bytesPerRow,
    timestampMicros: f.timestampMicros,
  ),
};

/// An order for the dart detection inside the [VisionPipeline]. Sent to the
/// background isolate, therefore an object and not a closure.
sealed class DetectionCommand {
  const DetectionCommand();

  /// Carries the order out.
  void applyTo(VisionPipeline pipeline);
}

/// Look for darts from now on; the board is empty.
class StartDetection extends DetectionCommand {
  /// Creates the order for the camera calibrated by [calibration].
  const StartDetection(this.calibration);

  /// The calibration.
  final Calibration calibration;

  @override
  void applyTo(VisionPipeline pipeline) => pipeline.startDetection(calibration);
}

/// Stop looking for darts.
class StopDetection extends DetectionCommand {
  /// Creates the order.
  const StopDetection();

  @override
  void applyTo(VisionPipeline pipeline) => pipeline.stopDetection();
}

/// The turn is over: the darts have to be pulled before new ones count.
class EndDetectedTurn extends DetectionCommand {
  /// Creates the order.
  const EndDetectedTurn();

  @override
  void applyTo(VisionPipeline pipeline) =>
      pipeline.detector?.automaton.endTurn();
}

/// The current turn has [count] darts after input or undo by hand.
class SyncDarts extends DetectionCommand {
  /// Creates the order.
  const SyncDarts(this.count);

  /// Darts in the turn, 0–3.
  final int count;

  @override
  void applyTo(VisionPipeline pipeline) =>
      pipeline.detector?.automaton.syncDarts(count);
}

/// The camera was restarted, the board has not changed.
class ResumePipeline extends DetectionCommand {
  /// Creates the order.
  const ResumePipeline();

  @override
  void applyTo(VisionPipeline pipeline) => pipeline.reset();
}

/// Attach the pictures of every comparison to the results (debug view).
class KeepSnapshots extends DetectionCommand {
  /// Creates the order.
  const KeepSnapshots(this.keep);

  /// Whether to attach them.
  final bool keep;

  @override
  void applyTo(VisionPipeline pipeline) => pipeline.keepSnapshots = keep;
}

/// Runs the [VisionPipeline] on camera frames.
abstract class FrameProcessor {
  /// Takes [frame] unless still busy with an earlier one. Returns `false`
  /// when the frame was dropped. Never queues frames: a backlog would only
  /// make the results older.
  bool trySubmit(CameraFrame frame);

  /// Results, one per accepted frame.
  Stream<PipelineResult> get results;

  /// Applies new thresholds.
  void updateConfig(VisionConfig config);

  /// Restricts the motion measurement to [region] (frame pixels, e.g. the
  /// board outline from the calibration); `null` measures the whole frame.
  void updateRegion(List<ImagePoint>? region);

  /// Controls the dart detection.
  void control(DetectionCommand command);

  /// Keeps (or stops keeping) the shrunk frames of the last seconds.
  void setKeepSequence(bool keep);

  /// The kept frames, oldest first (empty if none are kept).
  Future<List<GrayFrame>> takeSequence();

  /// Stops processing and frees resources.
  Future<void> dispose();
}

/// Creates a processor with the given start configuration.
typedef FrameProcessorFactory = Future<FrameProcessor> Function(
  VisionConfig config,
);

/// Processes frames synchronously on the calling isolate. Used in tests;
/// the app uses the background isolate ([VisionWorker]).
class InlineFrameProcessor implements FrameProcessor {
  /// Creates the processor.
  InlineFrameProcessor(VisionConfig config)
    : _pipeline = VisionPipeline(config: config);

  final VisionPipeline _pipeline;
  final StreamController<PipelineResult> _results = StreamController.broadcast(
    sync: true,
  );

  @override
  bool trySubmit(CameraFrame frame) {
    _results.add(_pipeline.process(grayFromCameraFrame(frame)));
    return true;
  }

  @override
  Stream<PipelineResult> get results => _results.stream;

  @override
  void updateConfig(VisionConfig config) => _pipeline.config = config;

  @override
  void updateRegion(List<ImagePoint>? region) => _pipeline.region = region;

  @override
  void control(DetectionCommand command) => command.applyTo(_pipeline);

  /// The running detection, if any (for tests).
  ThrowDetector? get detector => _pipeline.detector;

  /// The motion area currently in use (for tests).
  List<ImagePoint>? get region => _pipeline.region;

  @override
  void setKeepSequence(bool keep) => _pipeline.keepSequence = keep;

  @override
  Future<List<GrayFrame>> takeSequence() async => _pipeline.takeSequence();

  @override
  Future<void> dispose() => _results.close();
}
