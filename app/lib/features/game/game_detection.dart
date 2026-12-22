import 'dart:async';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../platform/frame_processor.dart';
import '../calibration/calibration_controller.dart';
import '../camera/camera_session.dart';
import 'game_controller.dart';

/// Something the player should know or do.
enum DetectionNotice {
  /// Motion, but no new dart: bounce-out or false alarm.
  nothingFound,

  /// Something changed that is not clearly a dart.
  unclear,

  /// A dart is no longer in the board, others are.
  dartLost,

  /// The turn is over, but darts are still in the board.
  dartsLeft,

  /// The darts were pulled early, the turn was ended.
  turnEndedEarly,
}

/// State of the dart detection during a match.
class GameDetectionState {
  /// Creates a state.
  const GameDetectionState({
    this.active = false,
    this.phase = TurnPhase.learning,
    this.notice,
    this.cameraMoved = false,
    this.darts = const [],
  });

  /// Whether the player confirmed the empty board and darts are counted.
  final bool active;

  /// What the detection is doing.
  final TurnPhase phase;

  /// The latest hint, if any.
  final DetectionNotice? notice;

  /// The phone was moved since the calibration.
  final bool cameraMoved;

  /// Darts found since the board was empty last (for the preview).
  final List<DetectedDart> darts;

  GameDetectionState _with({
    TurnPhase? phase,
    DetectionNotice? Function()? notice,
    bool? cameraMoved,
    List<DetectedDart>? darts,
  }) => GameDetectionState(
    active: active,
    phase: phase ?? this.phase,
    notice: notice == null ? this.notice : notice(),
    cameraMoved: cameraMoved ?? this.cameraMoved,
    darts: darts ?? this.darts,
  );
}

/// Connects the dart detection with the running match: detected darts are
/// entered like tapped ones, pulled darts end the turn, and everything the
/// player enters, corrects or undoes by hand is passed on to the detection.
class GameDetection extends Notifier<GameDetectionState> {
  StreamSubscription<PipelineResult>? _results;
  bool _applying = false;

  /// Turns ended so far, as last told to the detection.
  int _turns = 0;

  /// Darts in the current turn as the detection counts them.
  int _counted = 0;

  /// [GameDetectionState.cameraMoved] is only a guess: something has been in
  /// front of the board for long.
  bool _movedGuess = false;

  @override
  GameDetectionState build() {
    final camera = ref.read(cameraSessionProvider.notifier);
    _results = camera.results.listen(_onResult);
    ref
      ..listen(gameControllerProvider, (_, next) {
        if (next != null && !_applying) _reconcile(next.match);
      })
      // Another calibration: the board has to be learned again.
      ..listen(calibrationProvider, (_, _) {
        state = const GameDetectionState();
      })
      ..onDispose(() {
        unawaited(_results?.cancel());
        camera.stopDetection();
      });
    return const GameDetectionState();
  }

  CameraSession get _camera => ref.read(cameraSessionProvider.notifier);
  GameController get _game => ref.read(gameControllerProvider.notifier);
  X01Match? get _match => ref.read(gameControllerProvider)?.match;

  static int _turnsOf(X01Match m) => m.events.whereType<TurnEnded>().length;

  static int _dartsOf(X01Match m) => m.state.currentTurn?.darts.length ?? 0;

  /// Starts (or starts over): the player says that no dart is in the board.
  void start() {
    final match = _match;
    if (match == null || match.isFinished) return;
    _camera.startDetection();
    _turns = _turnsOf(match);
    _counted = 0;
    state = const GameDetectionState(active: true);
  }

  /// Hides the hint that the phone was moved.
  void dismissCameraMoved() => state = state._with(cameraMoved: false);

  void _onResult(PipelineResult r) {
    if (!state.active) return;
    final phase = r.phase;
    if (phase == null) return;
    _counted = r.dartsInTurn;
    for (final e in r.events) {
      _onEvent(e);
    }
    if (!state.active || phase == state.phase) return;
    // A new motion: the hint about the last one is out of date.
    final fresh = phase == TurnPhase.motion || phase == TurnPhase.removing;
    // The board looks as expected again: it was not the phone.
    final wrong = _movedGuess && phase != TurnPhase.occluded && !fresh;
    if (wrong) _movedGuess = false;
    state = state._with(
      phase: phase,
      notice: fresh ? () => null : null,
      cameraMoved: wrong ? false : null,
    );
  }

  void _onEvent(TurnEvent e) {
    switch (e) {
      case BoardLearned():
        // Darts entered before the detection started.
        final match = _match;
        if (match != null) _reconcile(match);
      case DartsFound():
        _enter(e);
      case NothingFound():
        _notice(DetectionNotice.nothingFound);
      case UnclearChange():
        _notice(DetectionNotice.unclear);
      case DartsLost():
        state = state._with(
          notice: () => DetectionNotice.dartLost,
          darts: [
            for (final d in state.darts)
              if (!e.darts.any((l) => l.point.distanceTo(d.point) < 8)) d,
          ],
        );
      case BoardOccluded():
        // Shown by the phase.
        break;
      case BoardCleared():
        final match = _match;
        final open = e.early && match != null && _dartsOf(match) > 0;
        state = state._with(
          darts: const [],
          notice: () => open ? DetectionNotice.turnEndedEarly : null,
        );
        if (open) {
          _apply(_game.endTurn);
          // The detection has already started the next turn.
          final after = _match;
          if (after != null) _turns = _turnsOf(after);
        }
      case DartsLeft():
        _notice(DetectionNotice.dartsLeft);
      case CameraMoved():
        appLog.warning(
          'detection',
          e.pixels == null
              ? 'Scheibe lange verdeckt oder Handy stark verschoben'
              : 'Handy bewegt: ${e.pixels!.toStringAsFixed(1)} px',
        );
        _movedGuess = e.pixels == null;
        state = state._with(cameraMoved: true);
    }
  }

  void _notice(DetectionNotice n) => state = state._with(notice: () => n);

  void _enter(DartsFound e) {
    final latency = e.latencyMicros ~/ 1000;
    state = state._with(
      darts: [...state.darts, ...e.darts],
      notice: () => null,
    );
    unawaited(HapticFeedback.selectionClick());
    _apply(() {
      for (final d in e.darts) {
        appLog.info('detection', '$d nach $latency ms');
        final match = _match;
        // A second dart does not count after a bust or checkout.
        if (match == null || _turnsOf(match) != _turns) break;
        _game.throwDart(
          DartThrown(
            d.field,
            source: DartSource.classic,
            confidence: d.confidence,
            point: d.point,
            prediction: d.toPrediction(latencyMs: latency),
          ),
        );
      }
    });
    final match = _match;
    if (match != null) _reconcile(match);
  }

  /// Changes the match without passing the change back to the detection.
  void _apply(void Function() change) {
    _applying = true;
    try {
      change();
    } finally {
      _applying = false;
    }
  }

  /// Tells the detection where the match stands if the two differ.
  void _reconcile(X01Match match) {
    if (!state.active) return;
    final turns = _turnsOf(match);
    final darts = _dartsOf(match);
    if (match.isFinished) return;
    if (turns > _turns) {
      _camera.controlDetection(const EndDetectedTurn());
      if (darts > 0) _camera.controlDetection(SyncDarts(darts));
    } else if (turns < _turns || darts != _counted) {
      _camera.controlDetection(SyncDarts(darts));
    }
    _turns = turns;
    _counted = darts;
  }
}

/// The dart detection of the running match. Exists only while the camera
/// panel of the match is shown.
final gameDetectionProvider =
    NotifierProvider.autoDispose<GameDetection, GameDetectionState>(
      GameDetection.new,
    );

/// Whether [dart] was detected with so little confidence that the player
/// should check it. A correction (or confirmation) by hand clears it.
bool isUncertain(ThrownDart dart, VisionConfig config) {
  final c = dart.confidence;
  return dart.source != DartSource.manual &&
      c != null &&
      c < config.minConfidence;
}
