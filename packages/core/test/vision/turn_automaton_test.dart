import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

/// Answers the automaton's questions from a script instead of pictures.
class _FakeObserver implements BoardObserver {
  BoardChange next = const BoardChange(ChangeKind.none);
  bool empty = false;
  double? shift;
  final accepted = <String>[];
  int? askedFor;

  @override
  BoardChange compare({required int maxDarts}) {
    askedFor = maxDarts;
    return next;
  }

  @override
  bool looksEmpty() => empty;

  @override
  void accept({required bool empty}) => accepted.add(empty ? 'empty' : 'darts');

  @override
  double? cameraShift() => shift;
}

DetectedDart _dart(DartField field) => DetectedDart(
  tip: const ImagePoint(1, 2),
  direction: (x: 0, y: -1),
  expectedDirection: (x: 0, y: -1),
  point: const Dartboard().centerOf(field),
  field: field,
  confidence: 0.9,
  doubts: const {},
  support: 1,
  elongation: 4,
  lengthMm: 140,
  area: Int32List(0),
);

BoardChange _darts(List<DartField> fields) =>
    BoardChange(ChangeKind.darts, darts: [for (final f in fields) _dart(f)]);

/// Feeds the automaton SYNTHETIC motion values at 30 frames per second.
class _Rig {
  _Rig() {
    automaton = TurnAutomaton(observer);
    expect(run(20, 0), [isA<BoardLearned>()]);
    observer.accepted.clear();
  }

  final observer = _FakeObserver();
  late final TurnAutomaton automaton;
  int _frame = 0;

  List<TurnEvent> run(int frames, double motion) => [
    for (var i = 0; i < frames; i++)
      ...automaton.update(
        MotionSample(
          timestampMicros: _frame++ * 33333,
          motion: motion,
          threshold: 6,
          noise: 1,
          shift: 0,
          isMoving: motion >= 0.003,
        ),
      ),
  ];

  /// Motion for [moving] frames, then still until the picture settled.
  List<TurnEvent> change(int moving, {double motion = 0.02}) => [
    ...run(moving, motion),
    ...run(14, 0),
  ];

  List<TurnEvent> throwDarts(List<DartField> fields, {int moving = 4}) {
    observer.next = _darts(fields);
    return change(moving);
  }

  void phase(TurnPhase p) => expect(automaton.phase, p);
}

void main() {
  final t20 = DartField.tripleOf(20);
  final s1 = DartField.singleOf(1);

  test('normal turn: three darts, then pulling', () {
    final rig = _Rig()..phase(TurnPhase.waiting);
    expect(rig.automaton.isQuiet, isTrue);
    for (var i = 1; i <= 3; i++) {
      expect(rig.run(4, 0.02), isEmpty);
      rig.phase(TurnPhase.motion);
      expect(rig.automaton.isQuiet, isFalse);
      rig.observer.next = _darts([t20]);
      final e = rig.run(14, 0).single as DartsFound;
      expect(e.darts.single.field, t20);
      expect(e.latencyMicros, inInclusiveRange(400000, 450000));
      expect(rig.observer.askedFor, 4 - i);
      expect(rig.automaton.dartsInTurn, i);
    }
    rig.phase(TurnPhase.turnComplete);
    expect(rig.observer.accepted, ['darts', 'darts', 'darts']);
    expect(rig.automaton.boardEmpty, isFalse);

    expect(rig.run(30, 0.3), isEmpty);
    rig.phase(TurnPhase.removing);
    rig.observer.empty = true;
    expect(
      rig.run(14, 0).single,
      isA<BoardCleared>().having((e) => e.early, 'early', false),
    );
    expect(rig.observer.accepted.last, 'empty');
    rig.phase(TurnPhase.waiting);
    expect(rig.automaton.dartsInTurn, 0);
    expect(rig.automaton.boardEmpty, isTrue);
  });

  test('two quick throws are two darts', () {
    final rig = _Rig();
    final e = rig.throwDarts([t20, s1], moving: 12).single as DartsFound;
    expect(e.darts, hasLength(2));
    expect(rig.automaton.dartsInTurn, 2);
    rig.phase(TurnPhase.waiting);
  });

  test('bounce-out: motion without a change', () {
    final rig = _Rig();
    expect(rig.change(4).single, isA<NothingFound>());
    expect(rig.automaton.dartsInTurn, 0);
    rig.phase(TurnPhase.waiting);
    // The player enters it by hand.
    rig.automaton.syncDarts(1);
    rig.throwDarts([t20]);
    expect(rig.observer.askedFor, 2);
    expect(rig.automaton.dartsInTurn, 2);
  });

  test('hand in the picture: waits until the board is free', () {
    final rig = _Rig();
    rig.observer.next = const BoardChange(ChangeKind.large);
    expect(rig.change(30, motion: 0.3).single, isA<BoardOccluded>());
    rig.phase(TurnPhase.occluded);
    // Looks again every second, without reporting it again.
    rig.observer.askedFor = null;
    expect(rig.run(45, 0), isEmpty);
    expect(rig.observer.askedFor, isNotNull);
    // The person leaves; a dart is there after all.
    expect(rig.throwDarts([t20]).single, isA<DartsFound>());
    rig.phase(TurnPhase.waiting);
    // The next hand is reported again.
    rig.observer.next = const BoardChange(ChangeKind.large);
    expect(rig.change(30).single, isA<BoardOccluded>());
  });

  test('somebody stands still, then the board is free without motion', () {
    final rig = _Rig();
    rig.observer.next = const BoardChange(ChangeKind.large);
    rig.change(30);
    rig.observer.next = const BoardChange(ChangeKind.none);
    expect(rig.run(45, 0).single, isA<NothingFound>());
    rig.phase(TurnPhase.waiting);
  });

  test('unclear change is accepted as the new reference', () {
    final rig = _Rig();
    rig.observer.next = const BoardChange(ChangeKind.unclear);
    expect(rig.change(4).single, isA<UnclearChange>());
    expect(rig.observer.accepted, ['darts']);
    expect(rig.automaton.boardEmpty, isFalse);
  });

  test('darts are left after the turn', () {
    final rig = _Rig();
    for (var i = 0; i < 3; i++) {
      rig.throwDarts([s1]);
    }
    rig.observer.next = const BoardChange(ChangeKind.unclear);
    expect(rig.change(40).single, isA<DartsLeft>());
    rig.phase(TurnPhase.turnComplete);
    rig.observer.next = const BoardChange(ChangeKind.large);
    expect(rig.change(40).single, isA<BoardOccluded>());
    rig.observer.empty = true;
    expect(rig.run(45, 0).single, isA<BoardCleared>());
    rig.phase(TurnPhase.waiting);
  });

  test('darts pulled before the turn is over', () {
    final rig = _Rig()..throwDarts([s1]);
    rig.observer.next = BoardChange(ChangeKind.darts, lost: [_dart(s1)]);
    expect(rig.change(20).single, isA<DartsLost>());
    expect(rig.automaton.dartsInTurn, 1);
    rig.observer.empty = true;
    expect(
      rig.change(20).single,
      isA<BoardCleared>().having((e) => e.early, 'early', true),
    );
    expect(rig.automaton.dartsInTurn, 0);
  });

  test('turn ended by hand, in every phase', () {
    // Darts in the board: they have to be pulled.
    final rig = _Rig()..throwDarts([s1]);
    rig.automaton.endTurn();
    rig.phase(TurnPhase.turnComplete);
    rig.observer.empty = true;
    expect(
      rig.change(20).single,
      isA<BoardCleared>().having((e) => e.early, 'early', false),
    );
    // Nothing in the board: the next turn begins at once.
    rig.automaton
      ..syncDarts(2)
      ..endTurn();
    rig.phase(TurnPhase.waiting);
    expect(rig.automaton.dartsInTurn, 0);
    // While something moves.
    rig.observer.empty = false;
    rig.throwDarts([s1]);
    rig.run(3, 0.1);
    rig.automaton.endTurn();
    rig.phase(TurnPhase.removing);
    // Undone again while moving.
    rig.automaton.syncDarts(1);
    rig.phase(TurnPhase.motion);
  });

  test('undo after the third dart reopens the turn', () {
    final rig = _Rig();
    for (var i = 0; i < 3; i++) {
      rig.throwDarts([s1]);
    }
    rig.automaton.endTurn();
    rig.phase(TurnPhase.turnComplete);
    rig.automaton.syncDarts(2);
    rig.phase(TurnPhase.waiting);
    expect(rig.throwDarts([t20]).single, isA<DartsFound>());
    rig.phase(TurnPhase.turnComplete);
    expect(() => rig.automaton.syncDarts(4), throwsRangeError);
  });

  test('phone moved: reported once until it fits again', () {
    final rig = _Rig();
    rig.observer.shift = 1.5;
    expect(rig.change(4).single, isA<NothingFound>());
    rig.observer.shift = 5;
    expect(rig.change(4), [
      isA<NothingFound>(),
      isA<CameraMoved>().having((e) => e.pixels, 'pixels', 5),
    ]);
    expect(rig.change(4).single, isA<NothingFound>());
    rig.observer.shift = 0;
    rig.change(4);
    rig.observer.shift = 5;
    expect(rig.change(4), hasLength(2));
  });

  test('learning again and changing the settings', () {
    final rig = _Rig()..throwDarts([s1]);
    rig.automaton.relearn();
    rig.phase(TurnPhase.learning);
    rig.automaton.endTurn();
    // Motion delays learning until the picture is still.
    expect(rig.run(10, 0.1), isEmpty);
    expect(rig.run(14, 0).single, isA<BoardLearned>());
    rig.automaton.config = const VisionConfig(settleMicros: 200000);
    expect(rig.automaton.config.settleMicros, 200000);
    rig.observer.next = _darts([t20]);
    rig.run(4, 0.02);
    expect(rig.run(8, 0).single, isA<DartsFound>());
  });
}
