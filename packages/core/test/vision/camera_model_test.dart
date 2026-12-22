import 'dart:math' as math;

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';
import 'package:test/test.dart';

void main() {
  final cameras = {
    'from below right': SyntheticCamera.placed(),
    'from the left': SyntheticCamera.placed(
      distance: 600,
      angleDegrees: 35,
      sideDegrees: 280,
    ),
    'looking past the bull': SyntheticCamera(
      position: const [250, -400, 500],
      target: const [30, 40, 0],
    ),
  };

  CameraModel modelOf(
    SyntheticCamera c, {
    double factor = 1,
    double fov = 65,
  }) => CameraModel.fromHomography(
    Homography([for (final v in c.boardToImage.m) v * factor]),
    width: c.width,
    height: c.height,
    hFovDegrees: fov,
  );

  test('frames that arrive in portrait (iOS) give the same camera', () {
    for (final camera in cameras.values) {
      final model = modelOf(camera);
      // The picture turned a quarter turn clockwise: (u, v) → (h − v, u).
      final turn = Homography([
        0,
        -1,
        camera.height.toDouble(),
        1,
        0,
        0,
        0,
        0,
        1,
      ]);
      final portrait = CameraModel.fromHomography(
        turn * Homography(camera.boardToImage.m),
        width: camera.height,
        height: camera.width,
      );
      expect(portrait.focal, closeTo(model.focal, 1e-9));
      final (x, y, z) = model.cameraCentre;
      final (px, py, pz) = portrait.cameraCentre;
      expect(
        [px, py, pz],
        [closeTo(x, 1e-6), closeTo(y, 1e-6), closeTo(z, 1e-6)],
      );
      final d = model.dartVector(const BoardPoint(50, 60));
      final pd = portrait.dartVector(const BoardPoint(50, 60));
      expect(pd.x, closeTo(-d.y, 1e-6));
      expect(pd.y, closeTo(d.x, 1e-6));
    }
  });

  cameras.forEach((name, camera) {
    test('recovers the pose of a synthetic camera $name', () {
      final model = modelOf(camera);
      final (x, y, z) = model.cameraCentre;
      expect(z, greaterThan(0));
      // Camera centre C = −Rᵀ·t of the synthetic camera.
      for (final (i, v) in [x, y, z].indexed) {
        var c = 0.0;
        for (var k = 0; k < 3; k++) {
          c -= camera.rotation[k][i] * camera.translation[k];
        }
        expect(v, closeTo(c, 1e-6));
      }
      expect(model.focal, closeTo(camera.focal, 1e-9));
    });

    test('dart direction equals the direct projection $name', () {
      final model = modelOf(camera);
      for (var a = 0.0; a < 360; a += 40) {
        final p = BoardPoint.polar(20 + a / 3, a);
        final d = model.dartVector(p);
        final from = camera.project(p.x, p.y);
        final to = camera.project(p.x, p.y, 20);
        expect(d.x, closeTo(to.x - from.x, 1e-6));
        expect(d.y, closeTo(to.y - from.y, 1e-6));
      }
    });

    test('the sign of the homography does not matter $name', () {
      final a = modelOf(camera);
      final b = modelOf(camera, factor: -3);
      expect(b.cameraCentre.$1, closeTo(a.cameraCentre.$1, 1e-6));
      expect(b.cameraCentre.$3, closeTo(a.cameraCentre.$3, 1e-6));
    });
  });

  test('view angle and scale', () {
    final model = modelOf(SyntheticCamera.placed(angleDegrees: 40));
    expect(model.viewAngleDegrees, closeTo(40, 1e-6));
    expect(
      model.pixelsPerMm(BoardPoint.origin),
      closeTo(model.focal / 700, 1e-6),
    );
  });

  test('a wrong field of view turns the direction only a little', () {
    final camera = SyntheticCamera.placed();
    final exact = modelOf(camera);
    for (final fov in [58.0, 72.0]) {
      final model = modelOf(camera, fov: fov);
      for (var a = 0.0; a < 360; a += 30) {
        final p = BoardPoint.polar(150, a);
        final d = model.dartVector(p);
        final e = exact.dartVector(p);
        final angle = (math.atan2(d.y, d.x) - math.atan2(e.y, e.x)).abs();
        expect(angle * 180 / math.pi, lessThan(12), reason: '$fov° at $a°');
      }
    }
  });

  test('nothing behind the camera', () {
    final model = modelOf(SyntheticCamera.placed());
    expect(model.project(0, 0, 5000), isNull);
    expect(
      () => CameraModel.fromHomography(
        Homography([0, 0, 1, 0, 0, 1, 0, 0, 1]),
        width: 640,
        height: 360,
      ),
      throwsA(isA<DegenerateHomographyException>()),
    );
  });
}
