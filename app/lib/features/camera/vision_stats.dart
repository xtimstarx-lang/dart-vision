import 'dart:collection';
import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';

/// Collects throughput and motion figures while the camera runs; the debug
/// screen and the setup assistant read them a few times per second.
class VisionStatsCollector {
  /// Number of motion samples kept for the chart (about 5 s at 30 fps).
  static const historyLength = 150;

  /// Camera frames per second.
  final RateMeter cameraRate = RateMeter();

  /// Processed frames per second.
  final RateMeter processedRate = RateMeter();

  /// Processing time per frame.
  final DurationStats processing = DurationStats();

  /// Recent motion samples, oldest first.
  final ListQueue<MotionSample> history = ListQueue();

  final Stopwatch _uptime = Stopwatch();
  int _dropped = 0;
  int _maxRss = 0;
  int? _firstMicros;
  int? _lastMovingMicros;
  PipelineResult? _last;

  /// Frames that arrived while the worker was busy.
  int get dropped => _dropped;

  /// The latest result.
  PipelineResult? get last => _last;

  /// Time since the camera started.
  Duration get uptime => _uptime.elapsed;

  /// How long the picture has been still, in frame time.
  Duration get stillFor {
    final last = _last;
    final since = _lastMovingMicros ?? _firstMicros;
    if (last == null || since == null) return Duration.zero;
    return Duration(microseconds: last.timestampMicros - since);
  }

  /// Memory used by the app process now and at most since the start, in
  /// bytes (0 where the platform does not report it).
  (int current, int max) get memory {
    var rss = 0;
    try {
      rss = ProcessInfo.currentRss;
    } on Object {
      // Not available on every platform.
    }
    if (rss > _maxRss) _maxRss = rss;
    return (rss, _maxRss);
  }

  /// Starts over (camera (re)started).
  void reset() {
    cameraRate.reset();
    processedRate.reset();
    processing.reset();
    history.clear();
    _dropped = 0;
    _firstMicros = null;
    _lastMovingMicros = null;
    _last = null;
    _uptime
      ..reset()
      ..start();
  }

  /// A frame arrived from the camera.
  void addCameraFrame(int timestampMicros) => cameraRate.tick(timestampMicros);

  /// A frame was dropped because the worker was busy.
  void addDropped() => _dropped++;

  /// The worker finished a frame.
  void addResult(PipelineResult r) {
    _firstMicros ??= r.timestampMicros;
    _last = r;
    processedRate.tick(r.timestampMicros);
    processing.add(r.processingMicros);
    if (r.motion.isMoving) _lastMovingMicros = r.timestampMicros;
    history.addLast(r.motion);
    if (history.length > historyLength) history.removeFirst();
  }
}
