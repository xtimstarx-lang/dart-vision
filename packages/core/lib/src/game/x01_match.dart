import '../board/board_point.dart';
import '../board/dart_field.dart';
import 'game_event.dart';
import 'x01_settings.dart';

/// A dart as evaluated within its turn.
class ThrownDart {
  /// Creates an evaluated dart.
  const ThrownDart({
    required this.eventIndex,
    required this.field,
    required this.source,
    required this.scored,
    required this.remainingBefore,
    required this.wasIn,
    this.confidence,
    this.point,
    this.isVoid = false,
  });

  /// Index of the [DartThrown] event in the match's event log; needed to
  /// correct this dart.
  final int eventIndex;

  /// Field the dart hit.
  final DartField field;

  /// How the field was determined.
  final DartSource source;

  /// Detection confidence, if any.
  final double? confidence;

  /// Hit position in board millimetres, if known.
  final BoardPoint? point;

  /// Points that counted towards the score (0 before a double-in, or when
  /// the dart is void).
  final int scored;

  /// Player's rest before this dart.
  final int remainingBefore;

  /// Whether the player was already "in" (double-in) before this dart.
  final bool wasIn;

  /// Thrown after a bust or checkout in the same turn (only possible after a
  /// correction): it does not count at all.
  final bool isVoid;
}

/// One turn (up to three darts) of one player.
class Turn {
  /// Creates a turn.
  const Turn({
    required this.playerIndex,
    required this.setNumber,
    required this.legNumber,
    required this.legIndex,
    required this.startRemaining,
    required this.darts,
    required this.bust,
    required this.checkout,
    required this.closed,
  });

  /// Index of the player in [X01Settings.players].
  final int playerIndex;

  /// Set number, starting at 1.
  final int setNumber;

  /// Leg number within the set, starting at 1.
  final int legNumber;

  /// Leg number over the whole match, starting at 0.
  final int legIndex;

  /// Rest at the start of the turn.
  final int startRemaining;

  /// Darts entered for this turn, including void ones.
  final List<ThrownDart> darts;

  /// Whether the turn busted: it scores 0 and the rest is reset.
  final bool bust;

  /// Whether the turn finished the leg.
  final bool checkout;

  /// Whether the turn is over (`false` only for the current turn).
  final bool closed;

  /// Darts that count (not void).
  Iterable<ThrownDart> get countedDarts => darts.where((d) => !d.isVoid);

  /// Points scored in the turn (0 for a bust).
  int get scored => bust ? 0 : countedDarts.fold(0, (sum, d) => sum + d.scored);

  /// Rest after the turn.
  int get remainingAfter => bust ? startRemaining : startRemaining - scored;

  /// Darts thrown for statistics: up to the bust or checkout, otherwise 3
  /// for a closed turn (darts not entered were thrown misses).
  int get dartsThrown {
    final counted = countedDarts.length;
    if (!closed || bust || checkout) return counted;
    return 3;
  }
}

/// State of one player at a point in the match.
class PlayerState {
  /// Creates a player state.
  const PlayerState({
    required this.name,
    required this.remaining,
    required this.isIn,
    required this.legsWonInSet,
    required this.setsWon,
    required this.legsWonTotal,
  });

  /// Player name.
  final String name;

  /// Current rest.
  final int remaining;

  /// Whether the player has scored the opening double (always true for
  /// straight-in).
  final bool isIn;

  /// Legs won in the current set (or in the match without sets).
  final int legsWonInSet;

  /// Sets won.
  final int setsWon;

  /// Legs won over the whole match.
  final int legsWonTotal;

  PlayerState _copy({
    int? remaining,
    bool? isIn,
    int? legsWonInSet,
    int? setsWon,
    int? legsWonTotal,
  }) => PlayerState(
    name: name,
    remaining: remaining ?? this.remaining,
    isIn: isIn ?? this.isIn,
    legsWonInSet: legsWonInSet ?? this.legsWonInSet,
    setsWon: setsWon ?? this.setsWon,
    legsWonTotal: legsWonTotal ?? this.legsWonTotal,
  );
}

/// Winner of a finished leg.
class LegResult {
  /// Creates a leg result.
  const LegResult({
    required this.legIndex,
    required this.setNumber,
    required this.legNumber,
    required this.winner,
    required this.starter,
  });

  /// Leg number over the match, starting at 0.
  final int legIndex;

  /// Set number, starting at 1.
  final int setNumber;

  /// Leg number within the set, starting at 1.
  final int legNumber;

  /// Index of the winner.
  final int winner;

  /// Index of the player who threw first in the leg.
  final int starter;
}

/// An X01 match: settings plus the event log. Immutable; every action
/// returns a new match. The state is derived by replaying the events.
class X01Match {
  /// Creates a match from settings and (optionally) existing events.
  X01Match(this.settings, [List<GameEvent> events = const []])
    : events = List.unmodifiable(events);

  /// Restores a match from [toJson].
  factory X01Match.fromJson(Map<String, Object?> json) => X01Match(
    X01Settings.fromJson(json['settings']! as Map<String, Object?>),
    [
      for (final e in json['events']! as List<Object?>)
        GameEvent.fromJson(e! as Map<String, Object?>),
    ],
  );

  /// Match settings.
  final X01Settings settings;

  /// Event log.
  final List<GameEvent> events;

  /// Current state (computed once per instance).
  late final X01State state = _replay(settings, events);

  /// Whether the match is over.
  bool get isFinished => state.isFinished;

  /// Adds a dart. Ends the turn automatically after the third dart, a bust
  /// or a checkout.
  X01Match throwDart(DartThrown dart) {
    if (isFinished) throw StateError('The match is already finished.');
    final next = X01Match(settings, [...events, dart]);
    final turn = next.state.currentTurn;
    if (turn != null &&
        (turn.bust || turn.checkout || turn.countedDarts.length >= 3)) {
      return X01Match(settings, [...next.events, const TurnEnded(auto: true)]);
    }
    return next;
  }

  /// Convenience for [throwDart] with manual input.
  X01Match throwField(DartField field) => throwDart(DartThrown(field));

  /// Ends the current turn early; missing darts count as thrown misses.
  X01Match endTurn() {
    if (isFinished) throw StateError('The match is already finished.');
    return X01Match(settings, [...events, const TurnEnded()]);
  }

  /// Whether there is anything to undo.
  bool get canUndo => events.isNotEmpty;

  /// Undoes the last action: an early turn end, or the last dart (together
  /// with the automatic turn end it caused).
  X01Match undo() {
    if (events.isEmpty) return this;
    final list = [...events];
    final last = list.removeLast();
    if (last is TurnEnded && last.auto) {
      // The automatic end belongs to the dart before it.
      if (list.isNotEmpty && list.last is DartThrown) list.removeLast();
    }
    return X01Match(settings, list);
  }

  /// Replaces the field of the dart at [eventIndex] (manual correction).
  /// The rest of the match is re-evaluated; turn boundaries stay as they
  /// were thrown.
  X01Match correct(int eventIndex, DartField field) {
    final event = events[eventIndex];
    if (event is! DartThrown) {
      throw ArgumentError.value(eventIndex, 'eventIndex', 'is not a dart');
    }
    final list = [...events];
    list[eventIndex] = event.corrected(field);
    var corrected = X01Match(settings, list);
    if (corrected.isFinished && corrected.state.eventsConsumed < list.length) {
      // The correction ended the match earlier: later events no longer apply.
      return X01Match(
        settings,
        list.sublist(0, corrected.state.eventsConsumed),
      );
    }
    // A correction may make the open turn complete (e.g. now a bust).
    final turn = corrected.state.currentTurn;
    if (!corrected.isFinished &&
        turn != null &&
        (turn.bust || turn.checkout || turn.countedDarts.length >= 3)) {
      corrected = X01Match(settings, [...list, const TurnEnded(auto: true)]);
    }
    return corrected;
  }

  /// JSON representation (settings and events).
  Map<String, Object?> toJson() => {
    'settings': settings.toJson(),
    'events': [for (final e in events) e.toJson()],
  };
}

/// Derived state of an [X01Match].
class X01State {
  /// Creates a state.
  const X01State({
    required this.players,
    required this.currentPlayer,
    required this.currentTurn,
    required this.turns,
    required this.legs,
    required this.setNumber,
    required this.legNumber,
    required this.legIndex,
    required this.legStarter,
    required this.winner,
    required this.eventsConsumed,
  });

  /// Players with rests and legs/sets won.
  final List<PlayerState> players;

  /// Index of the player whose turn it is.
  final int currentPlayer;

  /// The open turn (possibly with 0 darts), or `null` when the match is over.
  final Turn? currentTurn;

  /// All closed turns.
  final List<Turn> turns;

  /// Finished legs.
  final List<LegResult> legs;

  /// Current set, starting at 1.
  final int setNumber;

  /// Current leg within the set, starting at 1.
  final int legNumber;

  /// Current leg over the match, starting at 0.
  final int legIndex;

  /// Player who threw first in the current leg.
  final int legStarter;

  /// Index of the match winner, or `null` while the match runs.
  final int? winner;

  /// Number of events that were applied; events after the one that ended
  /// the match are ignored.
  final int eventsConsumed;

  /// Whether the match is over.
  bool get isFinished => winner != null;

  /// Rest of the current player, taking the darts of the open turn into
  /// account.
  int get currentRemaining {
    final turn = currentTurn;
    if (turn == null) return players[currentPlayer].remaining;
    return turn.remainingAfter;
  }

  /// Darts left in the open turn.
  int get dartsLeftInTurn {
    final turn = currentTurn;
    if (turn == null) return 0;
    return 3 - turn.countedDarts.length;
  }
}

X01State _replay(X01Settings s, List<GameEvent> events) {
  final n = s.players.length;
  var players = [
    for (final name in s.players)
      PlayerState(
        name: name,
        remaining: s.startScore,
        isIn: s.inMode == InMode.straightIn,
        legsWonInSet: 0,
        setsWon: 0,
        legsWonTotal: 0,
      ),
  ];
  var current = 0;
  var setNumber = 1;
  var legNumber = 1;
  var legIndex = 0;
  var setStarter = 0;
  var legStarter = 0;
  int? winner;
  final turns = <Turn>[];
  final legs = <LegResult>[];
  var pending = <(int, DartThrown)>[];

  Turn evaluate(bool closed) => _evaluateTurn(
    s,
    pending,
    players[current],
    playerIndex: current,
    setNumber: setNumber,
    legNumber: legNumber,
    legIndex: legIndex,
    closed: closed,
  );

  var consumed = 0;
  for (var i = 0; i < events.length && winner == null; i++) {
    final e = events[i];
    consumed = i + 1;
    switch (e) {
      case DartThrown():
        pending.add((i, e));
      case TurnEnded():
        final turn = evaluate(true);
        turns.add(turn);
        pending = [];
        final p = players[current];
        if (turn.checkout) {
          legs.add(
            LegResult(
              legIndex: legIndex,
              setNumber: setNumber,
              legNumber: legNumber,
              winner: current,
              starter: legStarter,
            ),
          );
          var legsInSet = p.legsWonInSet + 1;
          var sets = p.setsWon;
          var setWon = false;
          if (legsInSet >= s.legsToWinSet) {
            sets++;
            setWon = true;
            legsInSet = 0;
          }
          players[current] = p._copy(
            legsWonInSet: legsInSet,
            setsWon: sets,
            legsWonTotal: p.legsWonTotal + 1,
          );
          if (sets >= s.setsToWinMatch) {
            winner = current;
          }
          // New leg (and possibly new set): reset rests.
          players = [
            for (final q in players)
              q._copy(
                remaining: s.startScore,
                isIn: s.inMode == InMode.straightIn,
                legsWonInSet: setWon ? 0 : q.legsWonInSet,
              ),
          ];
          legIndex++;
          if (setWon) {
            setNumber++;
            legNumber = 1;
            setStarter = (setStarter + 1) % n;
            legStarter = setStarter;
          } else {
            legNumber++;
            legStarter = (legStarter + 1) % n;
          }
          current = legStarter;
        } else {
          players[current] = p._copy(
            remaining: turn.remainingAfter,
            isIn: turn.bust ? p.isIn : _isInAfter(p, turn),
          );
          current = (current + 1) % n;
        }
    }
  }

  return X01State(
    players: List.unmodifiable(players),
    currentPlayer: current,
    currentTurn: winner == null ? evaluate(false) : null,
    turns: List.unmodifiable(turns),
    legs: List.unmodifiable(legs),
    setNumber: setNumber,
    legNumber: legNumber,
    legIndex: legIndex,
    legStarter: legStarter,
    winner: winner,
    eventsConsumed: consumed,
  );
}

bool _isInAfter(PlayerState p, Turn turn) =>
    p.isIn || turn.countedDarts.any((d) => d.scored > 0);

Turn _evaluateTurn(
  X01Settings s,
  List<(int, DartThrown)> darts,
  PlayerState player, {
  required int playerIndex,
  required int setNumber,
  required int legNumber,
  required int legIndex,
  required bool closed,
}) {
  var remaining = player.remaining;
  var isIn = player.isIn;
  var bust = false;
  var checkout = false;
  final result = <ThrownDart>[];
  for (final (index, dart) in darts) {
    final field = dart.field;
    final over = bust || checkout || result.where((d) => !d.isVoid).length >= 3;
    if (over) {
      result.add(
        ThrownDart(
          eventIndex: index,
          field: field,
          source: dart.source,
          confidence: dart.confidence,
          point: dart.point,
          scored: 0,
          remainingBefore: remaining,
          wasIn: isIn,
          isVoid: true,
        ),
      );
      continue;
    }
    final wasIn = isIn;
    var scored = 0;
    if (isIn) {
      scored = field.points;
    } else if (field.isDouble) {
      // Double-in: the opening double already counts.
      isIn = true;
      scored = field.points;
    }
    final before = remaining;
    final after = remaining - scored;
    if (after < 0 ||
        (after == 1 && s.outMode.oneIsBust) ||
        (after == 0 && !s.outMode.canFinishWith(field))) {
      bust = true;
    } else {
      remaining = after;
      if (after == 0) checkout = true;
    }
    result.add(
      ThrownDart(
        eventIndex: index,
        field: field,
        source: dart.source,
        confidence: dart.confidence,
        point: dart.point,
        scored: scored,
        remainingBefore: before,
        wasIn: wasIn,
      ),
    );
  }
  return Turn(
    playerIndex: playerIndex,
    setNumber: setNumber,
    legNumber: legNumber,
    legIndex: legIndex,
    startRemaining: player.remaining,
    darts: List.unmodifiable(result),
    bust: bust,
    checkout: checkout,
    closed: closed,
  );
}
