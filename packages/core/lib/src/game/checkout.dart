import '../board/dart_field.dart';
import 'x01_settings.dart';

/// Suggests the best way to finish a rest ("checkout route").
///
/// Searches all combinations of up to three darts over the 62 scoring
/// fields. Ranking, in this order:
///
/// 1. fewest darts,
/// 2. lowest score of `2 × finishing rank + set-up ranks`, where the
///    finishing rank prefers doubles that can be halved often (D20, D16, D8,
///    D10, D18, D12, D4, D2, …) and the set-up rank prefers the big trebles
///    (T20, T19, T18, T17, T16), then singles (bigger slightly first), then
///    low trebles, and the bull only as a last resort,
/// 3. on a tie, the better first darts, then the better finishing field.
///
/// Ranking by the finishing double alone gave odd routes such as
/// "T17 Bull D20" for 141; this score gives the usual "T20 T19 D12".
class CheckoutCalculator {
  /// Creates a calculator for [outMode].
  CheckoutCalculator([this.outMode = OutMode.doubleOut]);

  /// Finish rule.
  final OutMode outMode;

  final Map<(int, int), List<DartField>?> _cache = {};

  /// Finishing doubles from most to least preferred (classic advice:
  /// doubles that can be halved several times come first).
  static const List<int> _doublePreference = [
    20, 16, 8, 10, 18, 12, 4, 2, 14, 6, //
    1, 3, 5, 7, 9, 11, 13, 15, 17, 19,
  ];

  /// Best route for [remaining] with at most [dartsLeft] darts, or `null`
  /// if the rest cannot be finished.
  List<DartField>? suggest(int remaining, {int dartsLeft = 3}) {
    if (dartsLeft < 1 || dartsLeft > 3 || remaining < 1) return null;
    return _cache.putIfAbsent((remaining, dartsLeft), () {
      for (var count = 1; count <= dartsLeft; count++) {
        final best = _best(remaining, count);
        if (best != null) return List.unmodifiable(best);
      }
      return null;
    });
  }

  /// Whether [remaining] can be finished with [dartsLeft] darts.
  bool isFinishable(int remaining, {int dartsLeft = 3}) =>
      suggest(remaining, dartsLeft: dartsLeft) != null;

  List<DartField>? _best(int remaining, int count) {
    final finishers = [
      for (final f in DartField.allScoring)
        if (outMode.canFinishWith(f)) f,
    ];
    List<DartField>? best;
    List<int>? bestKey;

    void consider(List<DartField> route) {
      final finish = _finishRank(route.last);
      final setup = [
        for (final f in route.sublist(0, route.length - 1)) _setupRank(f),
      ];
      final key = [setup.fold(2 * finish, (a, b) => a + b), ...setup, finish];
      if (bestKey == null || _compare(key, bestKey!) < 0) {
        best = route;
        bestKey = key;
      }
    }

    final all = DartField.allScoring;
    for (final last in finishers) {
      final rest = remaining - last.points;
      if (count == 1) {
        if (rest == 0) consider([last]);
      } else if (count == 2) {
        for (final a in all) {
          if (a.points == rest) consider([a, last]);
        }
      } else {
        if (rest < 2) continue;
        for (final a in all) {
          final r2 = rest - a.points;
          if (r2 < 1) continue;
          for (final b in all) {
            if (b.points == r2) consider([a, b, last]);
          }
        }
      }
    }
    return best;
  }

  int _finishRank(DartField f) => switch (f) {
    DoubleField(:final number) => _doublePreference.indexOf(number),
    BullField() => 20,
    TripleField(:final number) => 30 + (20 - number),
    SingleField(:final number) => 60 + (20 - number),
    OuterBullField() => 90,
    MissField() => 99,
  };

  int _setupRank(DartField f) => switch (f) {
    TripleField(:final number) when number >= 16 => 20 - number,
    SingleField(:final number) => 4 + (20 - number) ~/ 4,
    TripleField(:final number) => 6 + (15 - number),
    OuterBullField() => 20,
    BullField() => 22,
    DoubleField() => 20 + _finishRank(f),
    MissField() => 99,
  };

  static int _compare(List<int> a, List<int> b) {
    for (var i = 0; i < a.length && i < b.length; i++) {
      if (a[i] != b[i]) return a[i].compareTo(b[i]);
    }
    return a.length.compareTo(b.length);
  }
}
