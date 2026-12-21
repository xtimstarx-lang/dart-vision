import 'gray_frame.dart';
import 'motion_detector.dart';
import 'vision_config.dart';

/// What the pipeline found in one frame.
class PipelineResult {
  /// Creates a result.
  const PipelineResult({
    required this.timestampMicros,
    required this.width,
    required this.height,
    required this.motion,
    required this.processingMicros,
  });

  /// Capture time of the frame.
  final int timestampMicros;

  /// Width of the processed frame.
  final int width;

  /// Height of the processed frame.
  final int height;

  /// Motion measurement.
  final MotionSample motion;

  /// Time the pipeline needed for this frame.
  final int processingMicros;
}

/// The image processing chain, independent of where frames come from
/// (camera or recorded sequence) and where it runs (app isolate or test).
///
/// M3 contains the motion measurement; the throw state machine and dart
/// detection are added in later milestones.
class VisionPipeline {
  /// Creates a pipeline.
  VisionPipeline({VisionConfig config = const VisionConfig()})
    : _motion = MotionDetector(config);

  final MotionDetector _motion;
  final Stopwatch _watch = Stopwatch();

  /// Current settings.
  VisionConfig get config => _motion.config;
  set config(VisionConfig value) => _motion.config = value;

  /// The motion detector (e.g. to set a board mask).
  MotionDetector get motionDetector => _motion;

  /// Processes one frame.
  PipelineResult process(GrayFrame frame) {
    _watch
      ..reset()
      ..start();
    final motion = _motion.update(frame);
    _watch.stop();
    return PipelineResult(
      timestampMicros: frame.timestampMicros,
      width: frame.width,
      height: frame.height,
      motion: motion,
      processingMicros: _watch.elapsedMicroseconds,
    );
  }

  /// Forgets all state (e.g. after the camera restarted).
  void reset() => _motion.reset();
}
