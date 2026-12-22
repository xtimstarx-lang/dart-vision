import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'board_view.dart';
import 'calibration.dart';
import 'change_image.dart';
import 'classic_detector.dart';
import 'gray_frame.dart';
import 'motion_detector.dart';
import 'turn_automaton.dart';
import 'vision_config.dart';

/// Pictures and results of the last comparison, for the debug view.
class DetectionSnapshot {
  /// Creates a snapshot.
  const DetectionSnapshot({
    required this.picture,
    required this.analysis,
    required this.lost,
  });

  /// The analysed still picture (part [BoardView.crop] of the frame).
  final GrayFrame picture;

  /// Difference image, mask and darts.
  final ChangeAnalysis analysis;

  /// Darts of [analysis] that disappeared instead of being new.
  final List<DetectedDart> lost;
}

/// Finds darts in a stream of camera frames: keeps the reference pictures,
/// lets a [TurnAutomaton] decide when to compare, and compares with the
/// [ClassicDetector].
class ThrowDetector implements BoardObserver {
  /// Creates a detector for a calibrated camera.
  ThrowDetector(this.calibration, {VisionConfig config = const VisionConfig()})
    : _classic = ClassicDetector(
        BoardView(calibration, hFovDegrees: config.hFovDegrees),
        config: config,
      ) {
    automaton = TurnAutomaton(this, config: config);
  }

  /// The calibration in use.
  final Calibration calibration;

  ClassicDetector _classic;

  /// Decides what the changes mean.
  late final TurnAutomaton automaton;

  /// Quiet crops since the last motion, newest last.
  final Queue<GrayFrame> _still = Queue();
  _Reference? _reference;
  _Reference? _empty;
  GrayFrame? _whole;
  int _nextUpdate = 0;

  /// The last comparison, for the debug view.
  DetectionSnapshot? lastSnapshot;

  /// Geometry of the analysed part of the frame.
  BoardView get view => _classic.view;

  /// Settings; may be changed at any time.
  VisionConfig get config => _classic.config;
  set config(VisionConfig value) {
    if (value.hFovDegrees != _classic.config.hFovDegrees) {
      // The analysed part changes: the old pictures no longer fit.
      _classic = ClassicDetector(
        BoardView(calibration, hFovDegrees: value.hFovDegrees),
        config: value,
      );
      _still.clear();
      automaton
        ..config = value
        ..relearn();
      return;
    }
    _classic.config = value;
    automaton.config = value;
  }

  /// Processes the next [frame] with its motion measurement.
  List<TurnEvent> process(GrayFrame frame, MotionSample motion) {
    if (motion.isMoving) {
      _still.clear();
    } else {
      _still.addLast(view.cropOf(frame));
      while (_still.length > config.stillFrames) {
        _still.removeFirst();
      }
    }
    _whole = frame;
    final watch = Stopwatch()..start();
    final events = automaton.update(motion);
    _whole = null;
    if (automaton.isQuiet &&
        _still.length >= config.stillFrames &&
        motion.timestampMicros >= _nextUpdate) {
      _nextUpdate = motion.timestampMicros + config.referenceIntervalMicros;
      _followLight();
    }
    return [
      for (final e in events)
        if (e is DartsFound)
          DartsFound(
            e.timestampMicros,
            darts: e.darts,
            latencyMicros: e.latencyMicros + watch.elapsedMicroseconds,
          )
        else
          e,
    ];
  }

  /// Drops the quiet pictures collected so far, e.g. after the camera
  /// restarted. The references stay: the board has not changed.
  void forgetStill() => _still.clear();

  /// Learns the empty board again.
  void relearn() {
    _still.clear();
    automaton.relearn();
  }

  @override
  BoardChange compare({required int maxDarts}) {
    final reference = _reference;
    final current = _meanStill();
    if (reference == null || current == null) {
      return const BoardChange(ChangeKind.none);
    }
    // Look for up to three changes: besides new darts, old ones may have
    // fallen out or been pulled.
    final a = _classic.analyze(reference.picture(), current);
    final lost = <DetectedDart>[];
    final found = <DetectedDart>[];
    if (a.darts.isNotEmpty) {
      final empty = _empty;
      final fromEmpty = empty == null || identical(empty, reference)
          ? null
          : _difference(empty.picture(), current);
      for (final d in a.darts) {
        if (fromEmpty != null && _isGone(d, fromEmpty)) {
          lost.add(d);
        } else {
          found.add(d);
        }
      }
    }
    lastSnapshot = DetectionSnapshot(picture: current, analysis: a, lost: lost);
    final kept = found.length > maxDarts ? found.sublist(0, maxDarts) : found;
    final kind = a.kind == ChangeKind.darts && kept.isEmpty && lost.isEmpty
        ? ChangeKind.unclear
        : a.kind;
    return BoardChange(kind, darts: kept, lost: lost);
  }

  @override
  bool looksEmpty() {
    final empty = _empty;
    final current = _meanStill();
    if (empty == null || current == null) return false;
    final c = _difference(empty.picture(), current);
    if (c.changedFraction > config.largeChangeFraction) return false;
    final area = c.blobs.fold(0, (s, b) => s + b.pixels.length);
    final px = view.camera.pixelsPerMm(view.boardCentre);
    return area < 150 * px * px;
  }

  @override
  void accept({required bool empty}) {
    final current = _meanStill();
    if (current == null) return;
    final r = _Reference(current);
    _reference = r;
    if (empty) _empty = r;
  }

  @override
  double? cameraShift() {
    final anchors = calibration.anchors;
    final frame = _whole;
    if (anchors == null || frame == null) return null;
    return anchors.measure(frame)?.pixels;
  }

  /// Share of a dart's pixels that now look like the empty board.
  static bool _isGone(DetectedDart d, ChangeImage fromEmpty) {
    var same = 0;
    for (final i in d.area) {
      if (fromEmpty.difference[i] <= fromEmpty.low) same++;
    }
    return same > 0.6 * d.area.length;
  }

  ChangeImage _difference(GrayFrame reference, GrayFrame current) =>
      ChangeImage.compute(
        reference: reference.bytes,
        current: current.bytes,
        width: view.crop.width,
        height: view.crop.height,
        region: view.mask,
        regionCount: view.maskCount,
        config: config,
      );

  /// Mean of the last quiet frames.
  GrayFrame? _meanStill() =>
      _still.isEmpty ? null : GrayFrame.mean(_still.toList());

  /// Blends the current still picture into the reference, so that slow
  /// changes of the light do not add up.
  void _followLight() {
    final current = _meanStill();
    if (current == null) return;
    _reference?.blend(current, config.referenceWeight);
  }
}

/// A reference picture that can follow slow changes. Values are kept with 8
/// fractional bits, otherwise small steps would be lost to rounding.
class _Reference {
  _Reference(GrayFrame frame)
    : _width = frame.width,
      _height = frame.height,
      _values = Uint16List(frame.bytes.length) {
    for (var i = 0; i < _values.length; i++) {
      _values[i] = frame.bytes[i] << 8;
    }
  }

  final int _width;
  final int _height;
  final Uint16List _values;
  GrayFrame? _cached;

  void blend(GrayFrame frame, double weight) {
    final w = (weight * 256).round().clamp(0, 256);
    final b = frame.bytes;
    for (var i = 0; i < _values.length; i++) {
      final v = _values[i];
      _values[i] = v + ((((b[i] << 8) - v) * w) >> 8);
    }
    _cached = null;
  }

  GrayFrame picture() => _cached ??= () {
    final out = Uint8List(_values.length);
    for (var i = 0; i < out.length; i++) {
      out[i] = math.min(255, (_values[i] + 128) >> 8);
    }
    return GrayFrame(width: _width, height: _height, bytes: out);
  }();
}
