import 'dart:math' as math;

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

void main() {
  const board = Dartboard();

  DartField at(double r, double theta) =>
      board.fieldAt(BoardPoint.polar(r, theta));

  group('bulls and miss', () {
    test('centre is the bull', () {
      expect(board.fieldAt(BoardPoint.origin), DartField.bull);
    });

    test('r = 10 is the outer bull at any angle', () {
      for (var theta = 0.0; theta < 360; theta += 7.5) {
        expect(at(10, theta), DartField.outerBull, reason: 'θ = $theta');
      }
    });

    test('outside the double ring is a miss', () {
      expect(at(171, 0), DartField.miss);
      expect(at(250, 123), DartField.miss);
    });
  });

  group('rings at θ = 0° (the 20)', () {
    test('single, triple, double', () {
      expect(at(50, 0), const SingleField(20));
      expect(at(103, 0), const TripleField(20));
      expect(at(130, 0), const SingleField(20));
      expect(at(166, 0), const DoubleField(20));
    });
  });

  group('segment boundaries', () {
    test('around the 20', () {
      expect(at(130, 8.9), const SingleField(20));
      expect(at(130, 9.1), const SingleField(1));
      expect(at(130, 350.9), const SingleField(5));
      expect(at(130, 351.0), const SingleField(20));
    });

    test('negative and large angles are normalised', () {
      expect(board.segmentAt(-5), 20);
      expect(board.segmentAt(-10), 5);
      expect(board.segmentAt(365), 20);
      expect(board.segmentAt(720 + 18), 1);
    });
  });

  group('every segment at its centre angle', () {
    for (var i = 0; i < 20; i++) {
      final n = BoardSpec.segmentOrder[i];
      final theta = 18.0 * i;
      test('segment $n at θ = $theta°', () {
        expect(at(130, theta), SingleField(n));
        expect(at(50, theta), SingleField(n));
        expect(at(103, theta), TripleField(n));
        expect(at(166, theta), DoubleField(n));
        expect(board.segmentCenterAngle(n), theta);
      });
    }
  });

  group('ring boundaries follow the convention exactly', () {
    const spec = BoardSpec.standard;
    final cases = <double, BoardRegion>{
      spec.innerBullRadius: BoardRegion.bull,
      spec.innerBullRadius + 1e-9: BoardRegion.outerBull,
      spec.outerBullRadius: BoardRegion.outerBull,
      spec.outerBullRadius + 1e-9: BoardRegion.innerSingle,
      spec.tripleInnerRadius - 1e-9: BoardRegion.innerSingle,
      spec.tripleInnerRadius: BoardRegion.tripleRing,
      spec.tripleOuterRadius: BoardRegion.tripleRing,
      spec.tripleOuterRadius + 1e-9: BoardRegion.outerSingle,
      spec.doubleInnerRadius - 1e-9: BoardRegion.outerSingle,
      spec.doubleInnerRadius: BoardRegion.doubleRing,
      spec.doubleOuterRadius: BoardRegion.doubleRing,
      spec.doubleOuterRadius + 1e-9: BoardRegion.miss,
    };
    cases.forEach((r, region) {
      test('r = $r → $region', () {
        expect(board.regionAtRadius(r), region);
      });
    });
  });

  group('round trip', () {
    test('centre of every scoring field maps back to the field', () {
      for (final field in DartField.allScoring) {
        expect(board.fieldAt(board.centerOf(field)), field, reason: '$field');
      }
    });

    test('centre of every region of every segment maps back', () {
      for (final n in BoardSpec.segmentOrder) {
        for (final region in BoardRegion.values) {
          final hit = board.hitAt(board.regionCenter(n, region));
          expect(hit.region, region, reason: '$n $region');
          if (region != BoardRegion.bull && region != BoardRegion.outerBull) {
            expect(hit.segment, n, reason: '$n $region');
          }
        }
      }
    });

    test('miss centre scores nothing', () {
      expect(board.fieldAt(board.centerOf(DartField.miss)), DartField.miss);
    });
  });

  group('distanceToNearestBoundary', () {
    test('in the middle of the triple ring', () {
      // 4 mm to both triple wires; the segment wires are 103·sin 9° ≈ 16 mm.
      expect(
        board.distanceToNearestBoundary(BoardPoint.polar(103, 0)),
        closeTo(4, 1e-9),
      );
    });

    test('close to a segment wire', () {
      final p = BoardPoint.polar(130, 8.5);
      expect(
        board.distanceToNearestBoundary(p),
        closeTo(130 * math.sin(0.5 * math.pi / 180), 1e-9),
      );
    });

    test('inside the bull only rings count', () {
      expect(
        board.distanceToNearestBoundary(const BoardPoint(0, 1)),
        closeTo(5.35, 1e-9),
      );
    });
  });
}
