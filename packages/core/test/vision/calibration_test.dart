import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';
import 'package:test/test.dart';

void main() {
  final cam = SyntheticCamera.placed(); // 70 cm, 45°, from below
  final rim = [for (final p in CalibrationTargets.rimPoints()) cam.imageOf(p)];
  final bull = cam.imageOf(BoardPoint.origin);

  test('rim points are on the double ring, 90° apart', () {
    final pts = CalibrationTargets.rimPoints();
    expect(pts[0].x, closeTo(26.59, 0.01));
    expect(pts[0].y, closeTo(167.91, 0.01));
    expect(pts[1].x, closeTo(167.91, 0.01));
    expect(pts[1].y, closeTo(-26.59, 0.01));
    expect(pts[3].x, closeTo(-167.91, 0.01));
  });

  test('four exact points give a calibration that scores correctly', () {
    final result = Calibration.compute(rim, imageWidth: 1280, imageHeight: 720);
    expect(result.issues, isEmpty);
    final c = result.calibration!;
    expect(c.bullErrorMm, isNull);
    const board = Dartboard();
    for (final f in [
      DartField.parse('T20'),
      DartField.parse('D16'),
      DartField.parse('S5'),
      DartField.bull,
    ]) {
      final pixel = cam.imageOf(board.centerOf(f));
      expect(board.fieldAt(c.imageToBoard.toBoard(pixel)!), f);
    }
  });

  test('a fifth point checks the rim points', () {
    final exact = Calibration.compute(
      [...rim, bull],
      imageWidth: 1280,
      imageHeight: 720,
    ).calibration!;
    expect(exact.bullErrorMm, closeTo(0, 1e-6));
    expect(exact.hasBullWarning, isFalse);

    // K2 tapped 2 px off: still fine.
    final careful = Calibration.compute(
      [rim[0], ImagePoint(rim[1].x + 2, rim[1].y), rim[2], rim[3], bull],
      imageWidth: 1280,
      imageHeight: 720,
    ).calibration!;
    expect(careful.hasBullWarning, isFalse);

    // K2 tapped 30 px off: the bull no longer fits.
    final sloppy = Calibration.compute(
      [rim[0], ImagePoint(rim[1].x + 30, rim[1].y), rim[2], rim[3], bull],
      imageWidth: 1280,
      imageHeight: 720,
    ).calibration!;
    expect(sloppy.bullErrorMm, greaterThan(3));
    expect(sloppy.hasBullWarning, isTrue);
  });

  test('wrong order, collinear points and missing points are reported', () {
    expect(
      Calibration.compute(
        rim.reversed.toList(),
        imageWidth: 1280,
        imageHeight: 720,
      ).issues,
      [CalibrationIssue.notClockwise],
    );
    expect(
      Calibration.compute(
        const [
          ImagePoint(100, 100),
          ImagePoint(200, 101),
          ImagePoint(300, 102),
          ImagePoint(200, 300),
        ],
        imageWidth: 1280,
        imageHeight: 720,
      ).issues,
      contains(CalibrationIssue.collinear),
    );
    expect(
      Calibration.compute(
        rim.take(3).toList(),
        imageWidth: 1,
        imageHeight: 1,
      ).issues,
      [CalibrationIssue.tooFewPoints],
    );
  });

  test('a board that does not fit into the image is rejected', () {
    final result = Calibration.compute(
      rim,
      imageWidth: 400, // the rim points lie far outside
      imageHeight: 300,
    );
    expect(result.issues, [CalibrationIssue.boardOutsideImage]);
    expect(result.isValid, isFalse);
  });

  test('JSON round trip', () {
    final c = Calibration.compute(
      [...rim, bull],
      imageWidth: 1280,
      imageHeight: 720,
      now: DateTime.utc(2026, 12, 21, 18),
    ).calibration!;
    final back = Calibration.fromJson(c.toJson());
    expect(back.imageToBoard.m, c.imageToBoard.m);
    expect(back.points, c.points);
    expect(back.createdAt, c.createdAt);
    expect(back.bullErrorMm, c.bullErrorMm);
    expect(back.matchesImage(1280, 720), isTrue);
    expect(back.matchesImage(1920, 1080), isFalse);
  });

  test('wire model lies on the projected rings', () {
    final c = Calibration.compute(
      rim,
      imageWidth: 1280,
      imageHeight: 720,
    ).calibration!;
    final wires = WireModel.of(c);
    expect(wires.rings, hasLength(6));
    expect(wires.spokes, hasLength(20));
    expect(wires.labels.keys, containsAll([20, 3, 6, 11]));
    // Every point of the outer ring maps back to r = 170 mm.
    for (final p in wires.rings.last) {
      expect(c.imageToBoard.toBoard(p)!.radius, closeTo(170, 1e-6));
    }
    // The first spoke runs along the 20/1 boundary (θ = 9°).
    final (from, to) = wires.spokes.first;
    expect(c.imageToBoard.toBoard(from)!.angleDegrees, closeTo(9, 1e-6));
    expect(c.imageToBoard.toBoard(to)!.radius, closeTo(170, 1e-6));
  });

  test('polygon mask of the board outline', () {
    final c = Calibration.compute(
      rim,
      imageWidth: 1280,
      imageHeight: 720,
    ).calibration!;
    final outline = c.outline(170)!;
    final small = [for (final p in outline) p.scaled(0.25)];
    final mask = polygonMask(320, 180, small);
    final b = bull.scaled(0.25);
    expect(mask[b.y.floor() * 320 + b.x.floor()], 1);
    expect(mask[0], 0);
    expect(polygonMask(4, 4, const [ImagePoint(0, 0)]), everyElement(0));
    final square = polygonMask(10, 10, const [
      ImagePoint(2, 2),
      ImagePoint(8, 2),
      ImagePoint(8, 8),
      ImagePoint(2, 8),
    ]);
    expect(square.where((v) => v == 1).length, 36);
  });
}
