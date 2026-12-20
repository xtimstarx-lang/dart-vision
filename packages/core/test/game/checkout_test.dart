import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

String route(CheckoutCalculator c, int rest, [int darts = 3]) =>
    c.suggest(rest, dartsLeft: darts)?.map((f) => f.label).join(' ') ?? '-';

void main() {
  final c = CheckoutCalculator();

  test('classic routes from the specification', () {
    expect(route(c, 170), 'T20 T20 Bull');
    expect(route(c, 167), 'T20 T19 Bull');
    expect(route(c, 100), 'T20 D20');
    expect(route(c, 50, 1), 'Bull');
    expect(route(c, 2), 'D1');
    expect(route(c, 3), 'S1 D1');
    expect(route(c, 40), 'D20');
    expect(route(c, 32), 'D16');
  });

  test('routes match common checkout charts', () {
    // Rests where the usual charts agree; the first version ranked by the
    // finishing double alone and suggested "T17 Bull D20" for 141.
    const expected = {
      141: 'T20 T19 D12',
      132: 'T20 T16 D12',
      127: 'T20 T17 D8',
      116: 'T20 S16 D20',
      90: 'T18 D18',
      80: 'T20 D10',
      70: 'T18 D8',
      64: 'T16 D8',
      61: 'T15 D8',
      60: 'S20 D20',
      41: 'S9 D16',
      9: 'S1 D4',
    };
    expected.forEach((rest, r) => expect(route(c, rest), r, reason: '$rest'));
  });

  test('the bull is only a set-up dart when nothing else works', () {
    for (var r = 2; r <= 170; r++) {
      final rt = c.suggest(r);
      if (rt == null || rt.length < 2) continue;
      final setup = rt.sublist(0, rt.length - 1);
      if (setup.any((f) => f is BullField || f is OuterBullField)) {
        fail('$r: ${rt.map((f) => f.label).join(' ')}');
      }
    }
  });

  test('impossible three-dart finishes under double-out', () {
    final impossible = [
      for (var r = 2; r <= 170; r++)
        if (!c.isFinishable(r)) r,
    ];
    expect(impossible, [159, 162, 163, 165, 166, 168, 169]);
    expect(c.isFinishable(171), isFalse);
    expect(c.isFinishable(1), isFalse);
  });

  test('one-dart finishes are the doubles and the bull', () {
    final one = [
      for (var r = 1; r <= 60; r++)
        if (c.isFinishable(r, dartsLeft: 1)) r,
    ];
    expect(one, [for (var d = 2; d <= 40; d += 2) d, 50]);
  });

  test('two-dart maximum is 110 (T20 Bull)', () {
    expect(route(c, 110, 2), 'T20 Bull');
    expect(c.isFinishable(111, dartsLeft: 2), isFalse);
  });

  test('every suggested route adds up and ends on a double', () {
    for (var r = 2; r <= 170; r++) {
      final rt = c.suggest(r);
      if (rt == null) continue;
      expect(rt.fold<int>(0, (s, f) => s + f.points), r, reason: '$r');
      expect(rt.last.isDouble, isTrue, reason: '$r');
      expect(rt.length, lessThanOrEqualTo(3));
    }
  });

  test('fewer darts are preferred', () {
    expect(c.suggest(40)!.length, 1);
    expect(c.suggest(60)!.length, 2);
  });

  test('single-out and master-out', () {
    final single = CheckoutCalculator(OutMode.singleOut);
    expect(route(single, 1), 'S1');
    expect(route(single, 57, 1), 'T19');
    expect(single.isFinishable(180), isTrue);
    final master = CheckoutCalculator(OutMode.masterOut);
    expect(route(master, 60, 1), 'T20');
    expect(master.isFinishable(180), isTrue);
    expect(master.isFinishable(1), isFalse);
  });

  test('invalid input returns null', () {
    expect(c.suggest(0), isNull);
    expect(c.suggest(40, dartsLeft: 0), isNull);
    expect(c.suggest(40, dartsLeft: 4), isNull);
  });
}
