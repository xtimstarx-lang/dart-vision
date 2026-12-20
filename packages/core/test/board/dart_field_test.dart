import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

void main() {
  test('there are 62 distinct scoring fields', () {
    expect(DartField.allScoring, hasLength(62));
    expect(DartField.allScoring.toSet(), hasLength(62));
    expect(DartField.allScoring, isNot(contains(DartField.miss)));
  });

  test('points', () {
    expect(const SingleField(20).points, 20);
    expect(const DoubleField(20).points, 40);
    expect(const TripleField(20).points, 60);
    expect(DartField.outerBull.points, 25);
    expect(DartField.bull.points, 50);
    expect(DartField.miss.points, 0);
  });

  test('doubles and the bull finish under double-out', () {
    expect(const DoubleField(16).isDouble, isTrue);
    expect(DartField.bull.isDouble, isTrue);
    expect(DartField.outerBull.isDouble, isFalse);
    expect(const TripleField(20).isDouble, isFalse);
    expect(const TripleField(20).isTriple, isTrue);
  });

  test('labels round-trip through parse', () {
    for (final field in [...DartField.allScoring, DartField.miss]) {
      expect(DartField.parse(field.label), field);
    }
  });

  test('parse accepts common aliases', () {
    expect(DartField.parse('t20'), const TripleField(20));
    expect(DartField.parse(' D16 '), const DoubleField(16));
    expect(DartField.parse('50'), DartField.bull);
    expect(DartField.parse('DB'), DartField.bull);
    expect(DartField.parse('SB'), DartField.outerBull);
    expect(DartField.parse('0'), DartField.miss);
  });

  test('parse rejects invalid labels', () {
    for (final bad in ['T21', 'S0', 'X5', '', 'D', 'T2O']) {
      expect(() => DartField.parse(bad), throwsFormatException, reason: bad);
    }
  });

  test('equality and hashing', () {
    expect(const SingleField(5), const SingleField(5));
    expect(const SingleField(5), isNot(const DoubleField(5)));
    expect(DartField.singleOf(5).hashCode, const SingleField(5).hashCode);
  });
}
