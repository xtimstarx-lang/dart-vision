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

  /// The motion area currently in use (for tests).
  List<ImagePoint>? get region => _pipeline.region;

  @override
  void setKeepSequence(bool keep) => _pipeline.keepSequence = keep;

  @override
  Future<List<GrayFrame>> takeSequence() async => _pipeline.takeSequence();

  @override
  Future<void> dispose() => _results.close();
}
