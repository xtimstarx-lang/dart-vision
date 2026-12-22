import 'dart:convert';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';
import 'package:test/test.dart';

void main() {
  final board = SyntheticBoard(SyntheticCamera.placed());
  final calibration = board.calibration.withAnchors(board.render());

  test('finds the shift to a fraction of a pixel, also with other light', () {
    // The parabola pulls towards whole pixels at sharp edges, by up to 0.6
    // here. Good enough for a limit of 2 pixels.
    for (final (dx, dy) in [(0.0, 0.0), (1.4, -0.6), (-3.0, 5.0)]) {
      final s = calibration.anchors!.measure(
        board.render(shift: (dx, dy), gain: 0.7, offset: 20),
      )!;
      expect(s.anchors.length, greaterThanOrEqualTo(4));
      expect(
        s.pixels,
        closeTo(ImagePoint(dx, dy).distanceTo(const ImagePoint(0, 0)), 0.4),
      );
      expect(s.anchors.first.dx, closeTo(dx, 0.6));
      expect(s.anchors.first.dy, closeTo(dy, 0.6));
      expect(s.anchors.first.correlation, greaterThan(0.9));
    }
  });

  test('one covered point does not matter, all covered gives no result', () {
    final p = calibration.points.first;
    final one = board.render(
      hand: SyntheticHand(x: p.x, y: p.y, radiusX: 40, radiusY: 40),
    );
    expect(calibration.anchors!.measure(one)!.pixels, lessThan(0.3));
    expect(
      calibration.anchors!.measure(GrayFrame.filled(1280, 720, 90)),
      isNull,
    );
  });

  test('JSON round trip, also as part of the calibration', () {
    final json =
        jsonDecode(jsonEncode(calibration.toJson())) as Map<String, Object?>;
    final back = Calibration.fromJson(json).anchors!;
    expect(back.radius, calibration.anchors!.radius);
    expect(back.patches.length, calibration.anchors!.patches.length);
    expect(
      back.patches.first.pixels,
      calibration.anchors!.patches.first.pixels,
    );
    expect(Calibration.fromJson(board.calibration.toJson()).anchors, isNull);
  });

  test('points at the edge are left out, wrong sizes are refused', () {
    final a = CameraAnchors.fromFrame(board.render(), const [
      ImagePoint(3, 300),
      ImagePoint(640, 360),
    ]);
    expect(a.patches, hasLength(1));
    // A single patch is not enough for a statement.
    expect(a.measure(board.render()), isNull);
    expect(
      () => CameraAnchors(radius: 5, patches: a.patches),
      throwsArgumentError,
    );
    // A patch without any pattern cannot be found again.
    final flat = GrayFrame.filled(200, 200, 80);
    expect(
      CameraAnchors.fromFrame(flat, const [
        ImagePoint(50, 50),
        ImagePoint(100, 100),
      ]).measure(flat),
      isNull,
    );
  });

  test('the median needs an even number of patches handled, too', () {
    CameraShift shift(List<double> dx) => CameraShift([
      for (final x in dx) AnchorShift(dx: x, dy: 0, correlation: 1),
    ]);
    expect(shift([1, 9, 2]).pixels, 2);
    expect(shift([1, 2, 3, 9]).pixels, 2.5);
  });
}
