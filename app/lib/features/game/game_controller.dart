import 'dart:async';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/match_repository.dart';

/// Holds the running match and saves it after every change.
class GameController extends Notifier<StoredMatch?> {
  @override
  StoredMatch? build() => null;

  MatchRepository get _repo => ref.read(matchRepositoryProvider);

  /// Starts a new match.
  void start(X01Settings settings) => _set(StoredMatch.start(settings));

  /// Continues a stored match.
  void resume(StoredMatch match) => state = match;

  /// Records a dart.
  void throwDart(DartThrown dart) => _update((m) => m.throwDart(dart));

  /// Records a manually entered field.
  void throwField(DartField field) => throwDart(DartThrown(field));

  /// Ends the turn early.
  void endTurn() => _update((m) => m.endTurn());

  /// Undoes the last action.
  void undo() => _update((m) => m.undo());

  /// Corrects the dart at [eventIndex].
  void correct(int eventIndex, DartField field) =>
      _update((m) => m.correct(eventIndex, field));

  /// Starts a rematch with the same settings; the player order rotates so
  /// someone else throws first.
  void rematch() {
    final current = state;
    if (current == null) return;
    final s = current.match.settings;
    final players = [...s.players.skip(1), s.players.first];
    start(
      X01Settings(
        players: players,
        startScore: s.startScore,
        inMode: s.inMode,
        outMode: s.outMode,
        legsToWinSet: s.legsToWinSet,
        setsToWinMatch: s.setsToWinMatch,
      ),
    );
  }

  void _update(X01Match Function(X01Match) change) {
    final current = state;
    if (current == null) return;
    _set(current.withMatch(change(current.match)));
  }

  void _set(StoredMatch m) {
    state = m;
    // Saving happens in the background; the next change saves again anyway.
    unawaited(_repo.save(m).then((_) => ref.invalidate(storedMatchesProvider)));
  }
}

/// The running match, or `null` when none is active.
final gameControllerProvider = NotifierProvider<GameController, StoredMatch?>(
  GameController.new,
);
