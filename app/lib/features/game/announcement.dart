import 'package:dart_vision_core/dart_vision_core.dart';

import '../../l10n/app_localizations.dart';

/// What to say after the match changed from [before] to [after]: the score
/// of the turn that just ended and what is left, like the caller at a
/// tournament. `null` if no turn ended (single dart, undo, correction).
String? announcementFor(
  X01Match before,
  X01Match after,
  AppLocalizations l10n,
) {
  final old = before.state;
  final now = after.state;
  if (after.events.length <= before.events.length) return null;
  if (now.isFinished && !old.isFinished) {
    return l10n.sayMatchWon(now.players[now.legs.last.winner].name);
  }
  if (now.legs.length > old.legs.length) {
    return l10n.sayLegWon(now.players[now.legs.last.winner].name);
  }
  if (after.events.last is! TurnEnded || now.turns.isEmpty) return null;
  final turn = now.turns.last;
  if (turn.bust) return l10n.sayBust(turn.remainingAfter);
  return l10n.sayTurn(turn.scored, turn.remainingAfter);
}
