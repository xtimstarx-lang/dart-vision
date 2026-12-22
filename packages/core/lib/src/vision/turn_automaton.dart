import 'classic_detector.dart';
import 'motion_detector.dart';
import 'throw_state_machine.dart';
import 'vision_config.dart';

/// Where the detection stands within a turn (spec section 6.5).
enum TurnPhase {
  /// Learning what the empty board looks like.
  learning,

  /// Waiting for the next dart; the picture is still.
  waiting,

  /// Something moves in front of the board.
  motion,

  /// Someone stands in front of the board; waiting until it is free.
  occluded,

  /// The turn is over; waiting for the darts to be pulled.
  turnComplete,

  /// Motion after the end of the turn: the darts are being pulled.
  removing,
}

/// What the detection reports.
sealed class TurnEvent {
  const TurnEvent(this.timestampMicros);

  /// Time of the frame that led to the event.
  final int timestampMicros;
}

/// The empty board has been learned; the first dart may fly.
final class BoardLearned extends TurnEvent {
  /// Creates the event.
  const BoardLearned(super.timestampMicros);
}

/// One or more new darts are in the board.
final class DartsFound extends TurnEvent {
  /// Creates the event.
  const DartsFound(
    super.timestampMicros, {
    required this.darts,
    required this.latencyMicros,
  });

  /// The new darts.
  final List<DetectedDart> darts;

  /// Time from the last motion to the result, including the computation.
  final int latencyMicros;
}

/// Something moved, but nothing changed: a dart that bounced out or missed
/// the board, or somebody only passed by.
final class NothingFound extends TurnEvent {
  /// Creates the event.
  const NothingFound(super.timestampMicros);
}

/// Something changed that is not a dart for the detector. The player should
/// enter the throw by hand.
final class UnclearChange extends TurnEvent {
  /// Creates the event.
  const UnclearChange(super.timestampMicros);
}

/// A dart that was in the board is gone, but others are still there.
final class DartsLost extends TurnEvent {
  /// Creates the event.
  const DartsLost(super.timestampMicros, this.darts);

  /// The darts that disappeared.
  final List<DetectedDart> darts;
}

/// Someone stands in front of the board (or the light changed a lot).
final class BoardOccluded extends TurnEvent {
  /// Creates the event.
  const BoardOccluded(super.timestampMicros);
}

/// The board is empty again.
final class BoardCleared extends TurnEvent {
  /// Creates the event.
  const BoardCleared(super.timestampMicros, {required this.early});

  /// The darts were pulled before the turn was over.
  final bool early;
}

/// The turn is over, somebody was at the board, but darts are left in it.
final class DartsLeft extends TurnEvent {
  /// Creates the event.
  const DartsLeft(super.timestampMicros);
}

/// The phone was moved: the calibration no longer fits.
final class CameraMoved extends TurnEvent {
  /// Creates the event.
  const CameraMoved(super.timestampMicros, this.pixels);

  /// Shift of the picture in pixels, `null` if it is too large to measure.
  final double? pixels;
}

/// What the difference to the last accepted picture shows.
class BoardChange {
  /// Creates a result.
  const BoardChange(this.kind, {this.darts = const [], this.lost = const []});

  /// Kind of the change. [ChangeKind.darts] if [darts] or [lost] is filled.
  final ChangeKind kind;

  /// New darts.
  final List<DetectedDart> darts;

  /// Darts that disappeared.
  final List<DetectedDart> lost;
}

/// The pictures behind the [TurnAutomaton]. Separated from it, so that the
/// automaton can be tested with motion numbers alone.
abstract interface class BoardObserver {
  /// Compares the current still picture with the last accepted one and
  /// looks for at most [maxDarts] new darts.
  BoardChange compare({required int maxDarts});

  /// Whether the current still picture shows the empty board.
  bool looksEmpty();

  /// The current still picture becomes the one to compare with. With
  /// [empty] it is also the new picture of the empty board.
  void accept({required bool empty});

  /// Shift of the camera since the calibration in pixels; `null` if it
  /// cannot be measured (board covered, no reference stored).
  double? cameraShift();
}

/// Turns the motion measurement and the comparisons of an [BoardObserver]
/// into the events of a turn.
///
/// ```
/// learning ─(still)─► waiting ─(motion)─► motion ─(still)─► compare:
///    new darts        → DartsFound, waiting (after the third: turnComplete)
///    nothing          → NothingFound, waiting
///    not a dart       → UnclearChange, waiting
///    empty board      → BoardCleared(early), waiting
///    large change     → BoardOccluded, occluded ─(again every second)─► compare
/// turnComplete ─(motion)─► removing ─(still)─► empty? → BoardCleared, waiting
///                                              else  → DartsLeft, turnComplete
/// ```
///
/// The game may intervene at any time: [syncDarts] after darts entered or
/// undone by hand, [endTurn] when the turn ends for another reason (bust,
/// button), [relearn] when the player says the board is empty.
class TurnAutomaton {
  /// Creates the automaton.
  TurnAutomaton(this.observer, {VisionConfig config = const VisionConfig()})
    : _machine = ThrowStateMachine(config);

  /// Source of the picture comparisons.
  final BoardObserver observer;

  final ThrowStateMachine _machine;
  TurnPhase _phase = TurnPhase.learning;
  int _darts = 0;
  bool _boardEmpty = true;
  bool _turnOver = false;
  bool _occludedReported = false;
  bool _movedReported = false;
  int _occludedSince = 0;
  int? _firstFrame;
  int _nextLook = 0;

  /// Settings; may be changed at any time.
  VisionConfig get config => _machine.config;
  set config(VisionConfig value) => _machine.config = value;

  /// Current phase.
  TurnPhase get phase => _phase;

  /// Darts thrown in the current turn, including those entered by hand.
  int get dartsInTurn => _darts;

  /// Whether no dart is in the board as far as known.
  bool get boardEmpty => _boardEmpty;

  /// Whether the picture is still and may be used to follow slow changes of
  /// the light.
  bool get isQuiet =>
      _machine.phase == ThrowPhase.waiting &&
      (_phase == TurnPhase.waiting || _phase == TurnPhase.turnComplete);

  /// Feeds the motion measurement of the next frame. Call it after the
  /// observer has seen the frame.
  List<TurnEvent> update(MotionSample s) {
    final t = s.timestampMicros;
    final first = _firstFrame ??= t;
    final signal = _machine.update(s);
    switch (signal) {
      case MotionStarted():
        if (_phase == TurnPhase.waiting) _phase = TurnPhase.motion;
        if (_phase == TurnPhase.turnComplete) _phase = TurnPhase.removing;
        return const [];
      case MotionSettled():
        return switch (_phase) {
          TurnPhase.learning => _learn(t),
          TurnPhase.removing || TurnPhase.turnComplete => _lookAfterTurn(t),
          _ => _look(t, signal.endMicros),
        };
      case null:
        if (_machine.phase != ThrowPhase.waiting) return const [];
        if (_phase == TurnPhase.learning) {
          return t - first >= config.settleMicros ? _learn(t) : const [];
        }
        if (_phase == TurnPhase.occluded && t >= _nextLook) {
          return _turnOver ? _lookAfterTurn(t) : _look(t, t);
        }
        return const [];
    }
  }

  /// Tells the automaton that the current turn has [count] darts, after
  /// darts were entered, corrected or undone by hand. Reopens the turn if it
  /// was already over but the darts are still in the board.
  void syncDarts(int count) {
    if (count < 0 || count > 3) throw RangeError.range(count, 0, 3, 'count');
    _darts = count;
    if (count < 3 && _turnOver) {
      _turnOver = false;
      if (_phase == TurnPhase.turnComplete) _phase = TurnPhase.waiting;
      if (_phase == TurnPhase.removing) _phase = TurnPhase.motion;
    }
  }

  /// Ends the turn: bust, checkout, the button, or a third dart entered by
  /// hand. If darts are in the board, they have to be pulled first.
  void endTurn() {
    _darts = 0;
    if (_boardEmpty || _phase == TurnPhase.learning) {
      _turnOver = false;
      return;
    }
    _turnOver = true;
    if (_phase == TurnPhase.waiting) _phase = TurnPhase.turnComplete;
    if (_phase == TurnPhase.motion) _phase = TurnPhase.removing;
  }

  /// Learns the empty board again from the next still picture and starts a
  /// new turn.
  void relearn() {
    _machine.reset();
    _phase = TurnPhase.learning;
    _firstFrame = null;
    _darts = 0;
    _boardEmpty = true;
    _turnOver = false;
    _occludedReported = false;
    _movedReported = false;
  }

  List<TurnEvent> _learn(int t) {
    observer.accept(empty: true);
    _boardEmpty = true;
    _phase = TurnPhase.waiting;
    return [BoardLearned(t), ..._checkCamera(t)];
  }

  /// After motion during a turn.
  List<TurnEvent> _look(int t, int motionEnd) {
    if (!_boardEmpty && observer.looksEmpty()) return _cleared(t, early: true);
    final change = observer.compare(maxDarts: 3 - _darts);
    if (change.kind == ChangeKind.large) return _occluded(t);
    _occludedReported = false;
    _phase = TurnPhase.waiting;
    switch (change.kind) {
      case ChangeKind.none:
        return [NothingFound(t), ..._checkCamera(t)];
      case ChangeKind.unclear:
        observer.accept(empty: false);
        _boardEmpty = false;
        return [UnclearChange(t), ..._checkCamera(t)];
      case ChangeKind.darts:
        observer.accept(empty: false);
        _boardEmpty = false;
        _darts += change.darts.length;
        if (_darts >= 3) {
          _turnOver = true;
          _phase = TurnPhase.turnComplete;
        }
        return [
          if (change.lost.isNotEmpty) DartsLost(t, change.lost),
          if (change.darts.isNotEmpty)
            DartsFound(t, darts: change.darts, latencyMicros: t - motionEnd),
          ..._checkCamera(t),
        ];
      case ChangeKind.large:
        return const [];
    }
  }

  /// After motion when the turn is over.
  List<TurnEvent> _lookAfterTurn(int t) {
    if (observer.looksEmpty()) return _cleared(t, early: false);
    if (observer.compare(maxDarts: 0).kind == ChangeKind.large) {
      return _occluded(t);
    }
    _occludedReported = false;
    _phase = TurnPhase.turnComplete;
    observer.accept(empty: false);
    return [DartsLeft(t), ..._checkCamera(t)];
  }

  List<TurnEvent> _cleared(int t, {required bool early}) {
    observer.accept(empty: true);
    _boardEmpty = true;
    _turnOver = false;
    _occludedReported = false;
    _darts = 0;
    _phase = TurnPhase.waiting;
    return [BoardCleared(t, early: early), ..._checkCamera(t)];
  }

  List<TurnEvent> _occluded(int t) {
    _phase = TurnPhase.occluded;
    _nextLook = t + config.occludedRetryMicros;
    if (!_occludedReported) {
      _occludedReported = true;
      _occludedSince = t;
      return [BoardOccluded(t), ..._checkCamera(t)];
    }
    final moved = _checkCamera(t);
    if (moved.isNotEmpty || _movedReported) return moved;
    // Nobody stands still that long: the phone probably slipped so far that
    // the anchors are not found again.
    if (t - _occludedSince < config.occludedMovedMicros) return const [];
    _movedReported = true;
    return [CameraMoved(t, null)];
  }

  /// Compares the anchors. Darts, their shadows or a hand may cover some of
  /// them; the measurement needs half and takes the median.
  List<TurnEvent> _checkCamera(int t) {
    final shift = observer.cameraShift();
    if (shift == null) return const [];
    if (shift <= config.maxCameraShiftPx) {
      _movedReported = false;
      return const [];
    }
    if (_movedReported) return const [];
    _movedReported = true;
    return [CameraMoved(t, shift)];
  }
}
