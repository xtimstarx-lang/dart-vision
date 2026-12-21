import 'gray_frame.dart';
import 'image_ops.dart';
import 'image_point.dart';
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
/// M3 contains the motion measurement, M4 restricts it to the board
/// ([region]); the throw state machine and dart detection are added in
/// later milestones.
class VisionPipeline {
  /// Creates a pipeline.
  VisionPipeline({VisionConfig config = const VisionConfig()})
    : _motion = MotionDetector(config);

  final MotionDetector _motion;
  final Stopwatch _watch = Stopwatch();
  List<ImagePoint>? _region;
  int _maskWidth = -1;
  int _maskHeight = -1;

  /// Current settings.
  VisionConfig get config => _motion.config;
  set config(VisionConfig value) => _motion.config = value;

  /// The motion detector (e.g. to set a board mask).
  MotionDetector get motionDetector => _motion;

  /// Area of the frame in which motion counts, as a polygon in frame
  /// pixels (e.g. the board outline from the calibration); `null` uses the
  /// whole frame.
  List<ImagePoint>? get region => _region;
  set region(List<ImagePoint>? polygon) {
    _region = polygon == null ? null : List.unmodifiable(polygon);
    _maskWidth = -1;
    _maskHeight = -1;
    _motion.mask = null;
  }

  /// Processes one frame.
  PipelineResult process(GrayFrame frame) {
    _watch
      ..reset()
      ..start();
    _updateMask(frame);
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

  /// Builds the motion mask from [region] for the shrunk size of [frame]
  /// (again whenever that size changes).
  void _updateMask(GrayFrame frame) {
    final region = _region;
    if (region == null) return;
    final factor = _motion.factorFor(frame.width);
    final w = frame.width ~/ factor;
    final h = frame.height ~/ factor;
    if (w == _maskWidth && h == _maskHeight) return;
    _motion.mask = polygonMask(w, h, [
      for (final p in region) p.scaled(1 / factor),
    ]);
    _maskWidth = w;
    _maskHeight = h;
  }
}
