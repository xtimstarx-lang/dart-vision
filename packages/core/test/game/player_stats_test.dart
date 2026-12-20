import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

import 'x01_match_test.dart' show newMatch, play;

void main() {
  test('average, first 9 and score buckets', () {
    // Anna: 180, 140, 100, then 41 left after 501-420=81? Keep it simple:
    final m = play(newMatch(players: ['Anna']), '''
      T20 T20 T20
      T20 T20 D10
      T20 S20 S20
      S1 S1 S1
    ''');
    final s = PlayerStats.of(m, 0);
    expect(s.darts, 12);
    expect(s.points, 180 + 140 + 100 + 3);
    expect(s.average, closeTo(423 / 12 * 3, 1e-9));
    expect(s.first9Darts, 9);
    expect(s.first9Average, closeTo(420 / 9 * 3, 1e-9));
    expect(s.scores180, 1);
    expect(s.scores140, 1);
    expect(s.scores100, 1);
    expect(s.legsWon, 0);
    expect(s.dartsPerLegWon, isNull);
  });

  test('bust turns count darts but no points', () {
    final m = play(newMatch(start: 40, players: ['Anna']), 'T20');
    final s = PlayerStats.of(m, 0);
    expect(s.darts, 1);
    expect(s.points, 0);
    expect(s.average, 0);
  });

  test('checkout attempts and rate', () {
    // Anna at 40: miss the double twice, hit with the third dart.
    final m = play(newMatch(start: 40, players: ['Anna']), 'S20 S10 D5');
    final s = PlayerStats.of(m, 0);
    // Rests before the darts: 40 (finish), 20 (finish), 10 (finish).
    expect(s.checkoutAttempts, 3);
    expect(s.checkouts, 1);
    expect(s.checkoutRate, closeTo(1 / 3, 1e-9));
    expect(s.highestCheckout, 40);
    expect(s.legsWon, 1);
    expect(s.dartsPerLegWon, 3);
  });

  test('odd rests are no checkout attempts', () {
    final m = play(newMatch(start: 41, players: ['Anna']), 'S1 D20');
    final s = PlayerStats.of(m, 0);
    expect(s.checkoutAttempts, 1);
    expect(s.checkouts, 1);
  });

  test('statistics of several matches add up', () {
    final a = PlayerStats.of(
      play(newMatch(start: 40, players: ['A']), 'D20'),
      0,
    );
    final b = PlayerStats.of(
      play(newMatch(start: 60, players: ['A']), 'S20 D20'),
      0,
    );
    final sum = a + b;
    expect(sum.darts, 3);
    expect(sum.points, 100);
    expect(sum.legsWon, 2);
    expect(sum.highestCheckout, 60);
  });

  test('empty statistics have no averages', () {
    const s = PlayerStats();
    expect(s.average, isNull);
    expect(s.first9Average, isNull);
    expect(s.checkoutRate, isNull);
  });
}
