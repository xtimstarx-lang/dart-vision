import 'dart:convert';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

/// Applies darts given as labels; `END` ends the turn early.
X01Match play(X01Match match, String darts) {
  var m = match;
  for (final token in darts.split(RegExp(r'\s+')).where((t) => t.isNotEmpty)) {
    m = token == 'END' ? m.endTurn() : m.throwField(DartField.parse(token));
  }
  return m;
}

X01Match newMatch({
  int start = 501,
  List<String> players = const ['Anna', 'Ben'],
  InMode inMode = InMode.straightIn,
  OutMode outMode = OutMode.doubleOut,
  int legs = 1,
  int sets = 1,
}) => X01Match(
  X01Settings(
    players: players,
    startScore: start,
    inMode: inMode,
    outMode: outMode,
    legsToWinSet: legs,
    setsToWinMatch: sets,
  ),
);

void main() {
  group('turns', () {
    test('three darts end the turn and pass to the next player', () {
      final m = play(newMatch(), 'T20 T20 T20');
      expect(m.state.players[0].remaining, 321);
      expect(m.state.currentPlayer, 1);
      expect(m.state.turns, hasLength(1));
      expect(m.state.turns.single.scored, 180);
      expect(m.state.currentTurn!.darts, isEmpty);
      expect(m.events.last, isA<TurnEnded>());
    });

    test('open turn shows the running rest', () {
      final m = play(newMatch(), 'T20 S5');
      expect(m.state.currentRemaining, 436);
      expect(m.state.dartsLeftInTurn, 1);
      expect(m.state.players[0].remaining, 501, reason: 'turn not closed yet');
    });

    test('ending a turn early counts the missing darts as thrown', () {
      final m = play(newMatch(), 'S20 END');
      expect(m.state.players[0].remaining, 481);
      expect(m.state.currentPlayer, 1);
      expect(m.state.turns.single.dartsThrown, 3);
    });
  });

  group('bust', () {
    test('overshooting resets the rest and ends the turn', () {
      // Anna 40 → 32 after S8; then S20 S13 = 33 > 32 → bust.
      var m = play(newMatch(start: 40), 'S8 END S1 END');
      expect(m.state.players[0].remaining, 32);
      m = play(m, 'S20 S13');
      expect(m.state.turns.last.bust, isTrue);
      expect(m.state.turns.last.dartsThrown, 2);
      expect(m.state.players[0].remaining, 32);
      expect(m.state.currentPlayer, 1);
    });

    test('rest 1 is a bust under double-out', () {
      final m = play(newMatch(start: 21), 'S20');
      expect(m.state.turns.single.bust, isTrue);
      expect(m.state.players[0].remaining, 21);
    });

    test('rest 0 without a double is a bust', () {
      final m = play(newMatch(start: 20), 'S20');
      expect(m.state.turns.single.bust, isTrue);
      expect(m.state.players[0].remaining, 20);
    });
  });

  group('checkout', () {
    test('double finishes the leg, the other player starts the next', () {
      final m = play(newMatch(start: 32, legs: 2), 'D16');
      expect(m.state.legs, hasLength(1));
      expect(m.state.legs.single.winner, 0);
      expect(m.state.players[0].legsWonInSet, 1);
      expect(m.state.players.every((p) => p.remaining == 32), isTrue);
      expect(m.state.legStarter, 1);
      expect(m.state.currentPlayer, 1);
      expect(m.state.legNumber, 2);
      expect(m.isFinished, isFalse);
    });

    test('bull counts as a double', () {
      final m = play(newMatch(start: 50), 'Bull');
      expect(m.isFinished, isTrue);
      expect(m.state.winner, 0);
    });

    test('single-out: any field finishes, rest 1 is allowed', () {
      var m = play(
        newMatch(start: 21, players: ['Anna'], outMode: OutMode.singleOut),
        'S20 END',
      );
      expect(m.state.turns.single.bust, isFalse);
      expect(m.state.players[0].remaining, 1);
      m = play(m, 'S1');
      expect(m.isFinished, isTrue);
    });

    test('master-out: triples finish, singles do not', () {
      expect(
        play(newMatch(start: 60, outMode: OutMode.masterOut), 'T20').isFinished,
        isTrue,
      );
      final m = play(newMatch(start: 20, outMode: OutMode.masterOut), 'S20');
      expect(m.state.turns.single.bust, isTrue);
    });

    test('darts after a checkout are not possible', () {
      final m = play(newMatch(start: 40), 'D20');
      expect(m.isFinished, isTrue);
      expect(() => m.throwField(DartField.miss), throwsStateError);
      expect(m.endTurn, throwsStateError);
    });
  });

  group('double-in', () {
    test('darts before the first double score nothing', () {
      final m = play(newMatch(inMode: InMode.doubleIn), 'T20 S20 D10');
      expect(m.state.players[0].remaining, 481);
      expect(m.state.players[0].isIn, isTrue);
      expect(m.state.turns.single.darts.map((d) => d.scored), [0, 0, 20]);
    });

    test('a bust in the opening turn also undoes the opening', () {
      // Start 30: D10 opens (rest 10), T20 → bust.
      final m = play(newMatch(start: 30, inMode: InMode.doubleIn), 'D10 T20');
      expect(m.state.turns.single.bust, isTrue);
      expect(m.state.players[0].isIn, isFalse);
      expect(m.state.players[0].remaining, 30);
    });

    test('the bull opens as well', () {
      final m = play(newMatch(inMode: InMode.doubleIn), 'Bull END');
      expect(m.state.players[0].remaining, 451);
    });
  });

  group('legs and sets', () {
    test('first to 2 legs in 2 sets, starters alternate', () {
      // Start 40: one dart (D20) wins a leg.
      var m = newMatch(start: 40, legs: 2, sets: 2);
      // Set 1, leg 1: Anna starts and wins.
      m = play(m, 'D20');
      expect(m.state.currentPlayer, 1);
      // Set 1, leg 2: Ben starts, misses; Anna wins → set 1 to Anna.
      m = play(m, 'S1 END D20');
      expect(m.state.players[0].setsWon, 1);
      expect(m.state.players[0].legsWonInSet, 0);
      expect(m.state.setNumber, 2);
      expect(m.state.legNumber, 1);
      // Set 2 starts with Ben (set starter rotates).
      expect(m.state.currentPlayer, 1);
      m = play(m, 'D20'); // Ben wins set 2 leg 1
      expect(m.state.currentPlayer, 0); // Anna starts leg 2
      m = play(m, 'D20'); // Anna wins set 2 leg 2 → 1:1 legs
      expect(m.isFinished, isFalse);
      m = play(m, 'D20'); // Ben starts leg 3 and wins → set 2 to Ben
      expect(m.state.players[1].setsWon, 1);
      expect(m.state.setNumber, 3);
      expect(m.state.currentPlayer, 0); // set starter rotates back to Anna
      m = play(m, 'D20'); // Anna wins leg 1 of set 3
      m = play(m, 'D20'); // Ben wins leg 2
      expect(m.isFinished, isFalse);
      m = play(m, 'D20'); // Anna wins leg 3 → set 3 and match
      expect(m.isFinished, isTrue);
      expect(m.state.winner, 0);
      expect(m.state.players[0].legsWonTotal, 5);
      expect(m.state.players[1].legsWonTotal, 3);
    });
  });

  group('undo', () {
    test('undoes a single dart', () {
      final m = play(newMatch(), 'T20 S1').undo();
      expect(m.state.currentTurn!.darts.map((d) => d.field.label), ['T20']);
    });

    test('undo after the third dart reopens the turn', () {
      final m = play(newMatch(), 'T20 T20 T20').undo();
      expect(m.state.currentPlayer, 0);
      expect(m.state.currentTurn!.darts, hasLength(2));
      expect(m.state.currentRemaining, 381);
    });

    test('undo of an early turn end reopens the turn', () {
      final m = play(newMatch(), 'S20 END').undo();
      expect(m.state.currentPlayer, 0);
      expect(m.state.currentTurn!.darts, hasLength(1));
    });

    test('undo of a checkout restores the leg', () {
      final m = play(newMatch(start: 40, legs: 2), 'D20').undo();
      expect(m.state.legs, isEmpty);
      expect(m.state.currentRemaining, 40);
      expect(m.state.currentPlayer, 0);
    });

    test('undo works across leg boundaries', () {
      var m = play(newMatch(start: 40, legs: 3), 'D20 S5');
      expect(m.state.legNumber, 2);
      m = m.undo().undo();
      expect(m.state.legNumber, 1);
      expect(m.state.currentRemaining, 40);
      expect(m.events, isEmpty);
      expect(m.undo().events, isEmpty);
    });
  });

  group('corrections', () {
    test('correcting a dart in a closed turn updates the rest', () {
      var m = play(newMatch(), 'T20 T20 T20 S1 S1 S1');
      m = m.correct(0, const SingleField(20));
      expect(m.state.players[0].remaining, 501 - 140);
      expect(m.state.players[1].remaining, 498);
    });

    test('a correction that causes a bust voids the later darts', () {
      // Anna at 40: S10 S10 S10 → 10. Correct the first dart to T20 → bust.
      var m = play(newMatch(start: 40), 'S10 S10 S10');
      m = m.correct(0, const TripleField(20));
      final turn = m.state.turns.single;
      expect(turn.bust, isTrue);
      expect(turn.darts.map((d) => d.isVoid), [false, true, true]);
      expect(turn.dartsThrown, 1);
      expect(m.state.players[0].remaining, 40);
      expect(m.state.currentPlayer, 1, reason: 'turn structure is kept');
    });

    test('a correction that removes a bust keeps the turn boundary', () {
      // Anna at 40: T20 is a bust after one dart. Correct to S20 → 20 left,
      // the turn stays closed (she did not throw more darts).
      var m = play(newMatch(start: 40), 'T20 S1 S1 S1');
      m = m.correct(0, const SingleField(20));
      expect(m.state.turns.first.bust, isFalse);
      expect(m.state.turns.first.dartsThrown, 3);
      expect(m.state.players[0].remaining, 20);
      expect(m.state.players[1].remaining, 37);
    });

    test('a correction that makes a checkout ends the match early', () {
      var m = play(newMatch(start: 40), 'S20 S10 S5 S1 S1 S1');
      m = m.correct(0, const DoubleField(20));
      expect(m.isFinished, isTrue);
      expect(m.state.winner, 0);
      expect(m.events.length, m.state.eventsConsumed);
    });

    test('a correction in the open turn may close it', () {
      var m = play(newMatch(start: 40), 'S5');
      m = m.correct(0, const DoubleField(20));
      expect(m.isFinished, isTrue);
    });

    test('corrected darts are marked as manual', () {
      var m = newMatch().throwDart(
        const DartThrown(
          TripleField(20),
          source: DartSource.ml,
          confidence: 0.4,
        ),
      );
      m = m.correct(0, const TripleField(5));
      expect(m.state.currentTurn!.darts.single.source, DartSource.manual);
    });

    test('only darts can be corrected', () {
      final m = play(newMatch(), 'S1 END');
      expect(() => m.correct(1, DartField.miss), throwsArgumentError);
    });
  });

  test('JSON round trip restores the same state', () {
    final m =
        play(
          newMatch(start: 301, inMode: InMode.doubleIn, legs: 2),
          'D20 T20 T20 S1 S1 END T19 T19 T19',
        ).throwDart(
          const DartThrown(
            DoubleField(16),
            source: DartSource.classic,
            confidence: 0.9,
            point: BoardPoint(10.5, -3),
          ),
        );
    final json = jsonDecode(jsonEncode(m.toJson())) as Map<String, Object?>;
    final restored = X01Match.fromJson(json);
    expect(restored.events.length, m.events.length);
    expect(restored.state.currentRemaining, m.state.currentRemaining);
    expect(restored.state.currentPlayer, m.state.currentPlayer);
    final dart = restored.state.currentTurn!.darts.last;
    expect(dart.source, DartSource.classic);
    expect(dart.point, const BoardPoint(10.5, -3));
  });

  test('settings are validated', () {
    expect(() => X01Settings(players: []), throwsArgumentError);
    expect(
      () => X01Settings(players: List.filled(9, 'x')),
      throwsArgumentError,
    );
    expect(
      () => X01Settings(players: ['a'], startScore: 1),
      throwsArgumentError,
    );
    expect(
      () => X01Settings(players: ['a'], legsToWinSet: 0),
      throwsArgumentError,
    );
  });
}
