import 'x01_match.dart';
import 'x01_settings.dart';

/// Statistics of one player, as raw sums so that several matches can be
/// combined with [operator +].
class PlayerStats {
  /// Creates statistics from raw sums.
  const PlayerStats({
    this.darts = 0,
    this.points = 0,
    this.first9Darts = 0,
    this.first9Points = 0,
    this.checkoutAttempts = 0,
    this.checkouts = 0,
    this.scores100 = 0,
    this.scores140 = 0,
    this.scores180 = 0,
    this.highestCheckout = 0,
    this.legsWon = 0,
    this.dartsInWonLegs = 0,
  });

  /// Statistics of player [playerIndex] in [match].
  ///
  /// * Average: points ÷ darts × 3. Bust turns count 0 points with the darts
  ///   actually thrown.
  /// * First 9: the player's first three turns of every leg.
  /// * Checkout attempts: darts thrown while the rest could be finished with
  ///   one dart (and the player was "in").
  /// * 100+ / 140+ / 180: turns with 100–139, 140–179 and 180 points.
  factory PlayerStats.of(X01Match match, int playerIndex) {
    final settings = match.settings;
    final finishes = settings.outMode.oneDartFinishes;
    var darts = 0;
    var points = 0;
    var f9Darts = 0;
    var f9Points = 0;
    var attempts = 0;
    var checkouts = 0;
    var s100 = 0;
    var s140 = 0;
    var s180 = 0;
    var highest = 0;
    final turnsPerLeg = <int, int>{};
    final dartsPerLeg = <int, int>{};

    for (final turn in match.state.turns) {
      if (turn.playerIndex != playerIndex) continue;
      final thrown = turn.dartsThrown;
      final scored = turn.scored;
      darts += thrown;
      points += scored;
      dartsPerLeg[turn.legIndex] = (dartsPerLeg[turn.legIndex] ?? 0) + thrown;
      final turnNo = turnsPerLeg[turn.legIndex] =
          (turnsPerLeg[turn.legIndex] ?? 0) + 1;
      if (turnNo <= 3) {
        f9Darts += thrown;
        f9Points += scored;
      }
      for (final d in turn.countedDarts) {
        if (d.wasIn && finishes.contains(d.remainingBefore)) attempts++;
      }
      if (turn.checkout) {
        checkouts++;
        if (scored > highest) highest = scored;
      }
      if (scored == 180) {
        s180++;
      } else if (scored >= 140) {
        s140++;
      } else if (scored >= 100) {
        s100++;
      }
    }

    var legsWon = 0;
    var dartsInWon = 0;
    for (final leg in match.state.legs) {
      if (leg.winner != playerIndex) continue;
      legsWon++;
      dartsInWon += dartsPerLeg[leg.legIndex] ?? 0;
    }

    return PlayerStats(
      darts: darts,
      points: points,
      first9Darts: f9Darts,
      first9Points: f9Points,
      checkoutAttempts: attempts,
      checkouts: checkouts,
      scores100: s100,
      scores140: s140,
      scores180: s180,
      highestCheckout: highest,
      legsWon: legsWon,
      dartsInWonLegs: dartsInWon,
    );
  }

  /// Darts thrown.
  final int darts;

  /// Points scored.
  final int points;

  /// Darts within the first three turns of each leg.
  final int first9Darts;

  /// Points within the first three turns of each leg.
  final int first9Points;

  /// Darts thrown at a one-dart finish.
  final int checkoutAttempts;

  /// Legs finished.
  final int checkouts;

  /// Turns with 100–139 points.
  final int scores100;

  /// Turns with 140–179 points.
  final int scores140;

  /// Turns with 180 points.
  final int scores180;

  /// Highest finishing turn.
  final int highestCheckout;

  /// Legs won.
  final int legsWon;

  /// Darts the player needed in the legs they won.
  final int dartsInWonLegs;

  /// 3-dart average, or `null` without darts.
  double? get average => darts == 0 ? null : points / darts * 3;

  /// First-9 average, or `null` without darts.
  double? get first9Average =>
      first9Darts == 0 ? null : first9Points / first9Darts * 3;

  /// Checkout rate 0–1, or `null` without attempts.
  double? get checkoutRate =>
      checkoutAttempts == 0 ? null : checkouts / checkoutAttempts;

  /// Average darts per leg won, or `null` without won legs.
  double? get dartsPerLegWon => legsWon == 0 ? null : dartsInWonLegs / legsWon;

  /// Sum of two statistics (e.g. over several matches).
  PlayerStats operator +(PlayerStats o) => PlayerStats(
    darts: darts + o.darts,
    points: points + o.points,
    first9Darts: first9Darts + o.first9Darts,
    first9Points: first9Points + o.first9Points,
    checkoutAttempts: checkoutAttempts + o.checkoutAttempts,
    checkouts: checkouts + o.checkouts,
    scores100: scores100 + o.scores100,
    scores140: scores140 + o.scores140,
    scores180: scores180 + o.scores180,
    highestCheckout: highestCheckout > o.highestCheckout
        ? highestCheckout
        : o.highestCheckout,
    legsWon: legsWon + o.legsWon,
    dartsInWonLegs: dartsInWonLegs + o.dartsInWonLegs,
  );
}
