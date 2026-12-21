import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dartvision_app/data/calibration_store.dart';
import 'package:dartvision_app/features/calibration/calibration_editor.dart';
import 'package:dartvision_app/features/calibration/frame_painting.dart';
import 'package:dartvision_app/platform/orientation_lock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'calibration_test.dart' show bull, rim;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('editor', () {
    CalibrationEditor editor() => CalibrationEditor(
      imageWidth: 320,
      imageHeight: 180,
      clock: () => DateTime(2026, 12, 21),
    );

    test('points, checks and selection', () {
      final e = editor();
      expect(e.canAdd, isTrue);
      expect(e.result, isNull);
      for (final p in rim.take(3)) {
        e.add(p);
      }
      expect(e.result, isNull); // three points are not enough yet
      expect(e.selected, 2);
      e.add(rim[3]);
      expect(e.calibration, isNotNull);
      expect(e.calibration!.createdAt, DateTime(2026, 12, 21));
      e.add(bull);
      expect(e.canAdd, isFalse);
      expect(() => e.add(bull), throwsStateError);
      expect(e.calibration!.bullErrorMm, closeTo(0, 1e-6));

      expect(e.nearest(ImagePoint(rim[2].x + 3, rim[2].y), 10), 2);
      expect(e.nearest(const ImagePoint(0, 0), 10), isNull);

      e.move(1, const ImagePoint(-50, 500)); // clamped into the frame
      expect(e.points[1], const ImagePoint(0, 180));
      expect(e.calibration, isNull);

      e
        ..selected = 4
        ..removeLast();
      expect(e.selected, 3);
      expect(e.points, hasLength(4));
      e.clear();
      expect(e.points, isEmpty);
      expect(e.selected, isNull);
      expect(e.result, isNull);
      e.removeLast(); // nothing to remove
      expect(e.nextIndex, 0);
    });
  });

  group('store', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('calibration'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('saves and loads the calibration as JSON', () async {
      final store = CalibrationStore(File('${dir.path}/sub/calibration.json'));
      expect(await store.load(), isNull);
      final c = Calibration.compute(
        [...rim, bull],
        imageWidth: 320,
        imageHeight: 180,
        now: DateTime.utc(2026, 12, 21, 18),
      ).calibration!;
      await store.save(c);
      final back = (await store.load())!;
      expect(back.createdAt, c.createdAt);
      expect(back.points, c.points);
      final p = back.boardToImage.toImage(const BoardPoint(50, -20))!;
      final q = c.boardToImage.toImage(const BoardPoint(50, -20))!;
      expect(p.distanceTo(q), lessThan(1e-9));
      expect(File('${store.file.path}.tmp').existsSync(), isFalse);
    });

    test('a damaged file is ignored', () async {
      final file = File('${dir.path}/calibration.json')
        ..writeAsStringSync('{"kaputt": ');
      expect(await CalibrationStore(file).load(), isNull);
      expect(appLog.records.last.message, contains('unlesbar'));
    });
  });

  group('frame painting', () {
    test('the canvas matrix turns like DisplayRotation', () {
      for (var q = 0; q < 4; q++) {
        final r = DisplayRotation(q, 320, 180);
        final m = sensorToDisplayMatrix(r);
        for (final p in const [
          ImagePoint(0, 0),
          ImagePoint(320, 0),
          ImagePoint(12.5, 170),
        ]) {
          final x = m[0] * p.x + m[4] * p.y + m[12];
          final y = m[1] * p.x + m[5] * p.y + m[13];
          final d = r.toDisplay(p);
          expect(x, closeTo(d.x, 1e-9), reason: 'q=$q $p');
          expect(y, closeTo(d.y, 1e-9), reason: 'q=$q $p');
        }
      }
    });

    test('widget mapping round trip', () {
      final m = FrameMapping(
        const DisplayRotation(1, 320, 180),
        const Size(90, 160),
      );
      expect(m.scaleX, 0.5);
      expect(m.scaleY, 0.5);
      const p = ImagePoint(100, 40);
      expect(m.toWidget(p), const Offset(70, 50));
      expect(m.toSensor(m.toWidget(p)), p);
    });

    test('a gray frame becomes an image', () async {
      final bytes = Uint8List(4 * 3)..fillRange(0, 12, 128);
      final image = await grayFrameToImage(
        GrayFrame(width: 4, height: 2, stride: 6, bytes: bytes),
      );
      expect([image.width, image.height], [4, 2]);
      image.dispose();
    });
  });

  test('portrait lock is counted', () async {
    final calls = <List<DeviceOrientation>>[];
    final lock = OrientationLock((o) async => calls.add(o));
    lock
      ..acquire()
      ..acquire()
      ..release();
    expect(lock.isLocked, isTrue);
    expect(calls, [
      [DeviceOrientation.portraitUp],
    ]);
    lock
      ..release()
      ..release();
    expect(lock.isLocked, isFalse);
    expect(calls.last, isEmpty);
    expect(calls, hasLength(2));

    OrientationLock((o) async => throw StateError('no')).acquire();
    await Future<void>.delayed(Duration.zero);
    expect(appLog.records.last.message, contains('Ausrichtung'));
  });
}
