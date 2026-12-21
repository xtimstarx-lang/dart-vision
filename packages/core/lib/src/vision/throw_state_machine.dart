import 'dart:math' as math;

import 'motion_detector.dart';
import 'vision_config.dart';

/// Where the throw detection stands.
enum ThrowPhase {
  /// The picture is still; waiting for the next dart.
  waiting,

  /// Something moves in the board area.
  moving,

  /// The motion stopped; waiting until the picture stays still long enough.
  settling,
}

/// What the state machine reports.
sealed class ThrowSignal {
  const ThrowSignal(this.timestampMicros);

  /// Time of the frame that caused the signal.
  final int timestampMicros;
}

/// Motion began in the board area.
final class MotionStarted extends ThrowSignal {
  /// Creates the signal.
  const MotionStarted(super.timestampMicros);
}

/// The picture has been still for [VisionConfig.settleMicros] after motion:
/// time to look at what changed (M5: record it; M6: find the dart).
final class MotionSettled extends ThrowSignal {
  /// Creates the signal.
  const MotionSettled(
    super.timestampMicros, {
    required this.startMicros,
    required this.endMicros,
    required this.peakMotion,
    required this.long,
  });

  /// First moving frame.
  final int startMicros;

  /// Last moving frame.
  final int endMicros;

  /// Largest share of changed pixels during the motion.
  final double peakMotion;

  /// Longer than [VisionConfig.longMotionMicros]: probably a hand or darts
  /// being pulled rather than a single dart.
  final bool long;

  /// How long the motion lasted.
  int get durationMicros => endMicros - startMicros;
}

/// The throw state machine of spec section 6.5, first stage (M5): it turns
/// the per-frame motion measurement into "motion started" and "motion
/// settled". Deciding what the change was (dart, two darts, hand, nothing)
/// follows in M6.
///
/// ```
/// waiting ─(moving frame)─► moving ─(still frame)─► settling
/// settling ─(moving frame)─► moving        (e.g. a second dart right after)
/// settling ─(still for settleMicros)─► waiting   + MotionSettled
/// ```
class ThrowStateMachine {
  /// Creates the state machine.
  ThrowStateMachine([this.config = const VisionConfig()]);

  /// Timing settings; may be changed at any time.
  VisionConfig config;

  ThrowPhase _phase = ThrowPhase.waiting;
  int _start = 0;
  int _lastMoving = 0;
  double _peak = 0;

  /// Current phase.
  ThrowPhase get phase => _phase;

  /// Feeds the motion measurement of the next frame.
  ThrowSignal? update(MotionSample s) {
    final t = s.timestampMicros;
    switch (_phase) {
      case ThrowPhase.waiting:
        if (!s.isMoving) return null;
        _phase = ThrowPhase.moving;
        _start = t;
        _lastMoving = t;
        _peak = s.motion;
        return MotionStarted(t);
      case ThrowPhase.moving || ThrowPhase.settling:
        if (s.isMoving) {
          _phase = ThrowPhase.moving;
          _lastMoving = t;
          _peak = math.max(_peak, s.motion);
          return null;
        }
        _phase = ThrowPhase.settling;
        if (t - _lastMoving < config.settleMicros) return null;
        _phase = ThrowPhase.waiting;
        return MotionSettled(
          t,
          startMicros: _start,
          endMicros: _lastMoving,
          peakMotion: _peak,
          long: _lastMoving - _start > config.longMotionMicros,
        );
    }
  }

  /// Back to waiting without a signal (e.g. the user captured or ended by
  /// hand).
  void reset() {
    _phase = ThrowPhase.waiting;
    _peak = 0;
  }
}
