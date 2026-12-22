import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';
import 'package:image/image.dart' as img;
import 'package:test/test.dart';

/// Calibration of a SYNTHETIC camera (1280 × 720) seen from below right.
Calibration syntheticCalibration() {
  final cam = SyntheticCamera.placed(distance: 800, angleDegrees: 40);
  return Calibration.compute(
    [for (final p in CalibrationTargets.rimPoints()) cam.imageOf(p)],
    imageWidth: 1280,
    imageHeight: 720,
    now: DateTime.utc(2026, 12, 21, 18),
  ).calibration!;
}

SessionMeta meta(Calibration c) => SessionMeta(
  sessionId: 's-2026-12-21-01',
  createdAt: DateTime.utc(2026, 12, 21, 18),
  appVersion: '0.5.0',
  deviceModel: 'Testhandy',
  imageWidth: 1280,
  imageHeight: 720,
  displayQuarterTurns: 1,
  calibration: c,
  visionConfig: const VisionConfig(),
);

void main() {
  group('crop', () {
    test('around the board with margin, clipped to the frame', () {
      final c = syntheticCalibration();
      final crop = CropRect.aroundBoard(c);
      final outline = c.outline(Calibration.motionRegionRadiusMm)!;
      for (final p in outline) {
        expect(p.x, inInclusiveRange(crop.x, crop.x + crop.width));
        expect(p.y, inInclusiveRange(crop.y, crop.y + crop.height));
      }
      expect(crop.x, greaterThanOrEqualTo(0));
      expect(crop.y + crop.height, lessThanOrEqualTo(720));
      expect(CropRect.fromJson(crop.toJson()), crop);
      expect(crop.hashCode, CropRect.fromJson(crop.toJson()).hashCode);
      expect('$crop', startsWith('CropRect('));
      expect(const CropRect.full(10, 20), const CropRect(0, 0, 10, 20));
    });

    test('the whole frame if the board is not in front of the camera', () {
      final c = syntheticCalibration();
      // A board point behind the camera: the region radius is huge.
      final full = CropRect.aroundBoard(c, radiusMm: 1e6);
      expect(full, const CropRect.full(1280, 720));
    });
  });

  group('colour frames', () {
    test('YUV to RGB uses the JPEG formulas', () {
      // 2 × 2 frame, one chroma sample: pure red is Y 76, U 85, V 255.
      final f = YuvFrame(
        y: GrayFrame(
          width: 2,
          height: 2,
          bytes: Uint8List.fromList([76, 76, 76, 76]),
        ),
        u: Uint8List.fromList([85]),
        v: Uint8List.fromList([255]),
      );
      expect(f.hasColor, isTrue);
      final rgb = f.pixels(const CropRect(1, 1, 1, 1));
      expect(rgb[0], closeTo(254, 2));
      expect(rgb[1], closeTo(0, 2));
      expect(rgb[2], closeTo(0, 2));
      expect(() => YuvFrame(y: f.y, u: Uint8List(1)), throwsArgumentError);
    });

    test('a crop becomes a JPEG of the right size, gray or colour', () {
      final y = Uint8List(64 * 48);
      for (var i = 0; i < y.length; i++) {
        y[i] = i % 64 * 4;
      }
      final gray = YuvFrame(y: GrayFrame(width: 64, height: 48, bytes: y));
      const crop = CropRect(8, 4, 40, 30);
      expect(gray.pixels(crop), hasLength(40 * 30));
      final jpeg = gray.encodeJpeg(crop);
      final decoded = img.decodeJpg(jpeg)!;
      expect([decoded.width, decoded.height], [40, 30]);
      // Brightness of the crop's left column: x = 8 → 32, gray in all
      // three channels (the encoder would tint one-channel images red).
      final p = decoded.getPixel(0, 10);
      expect(p.r, closeTo(32, 6));
      expect(p.g, closeTo(p.r, 3));
      expect(p.b, closeTo(p.r, 3));

      final colour = YuvFrame(
        y: gray.y,
        u: Uint8List(32 * 24)..fillRange(0, 32 * 24, 128),
        v: Uint8List(32 * 24)..fillRange(0, 32 * 24, 128),
      );
      final c = img.decodeJpg(colour.encodeJpeg(crop))!;
      expect(c.getPixel(0, 10).r, closeTo(32, 6));
    });

    test('chroma planes are packed from strided camera buffers', () {
      // Interleaved U/V (pixel stride 2) with 2 bytes of row padding.
      final bytes = Uint8List.fromList([1, 2, 3, 4, 0, 0, 5, 6, 7, 8]);
      expect(
        packChromaPlane(
          bytes,
          width: 2,
          height: 2,
          rowStride: 6,
          pixelStride: 2,
        ),
        [1, 3, 5, 7],
      );
      expect(
        packChromaPlane(
          bytes,
          width: 2,
          height: 2,
          rowStride: 6,
          pixelStride: 2,
          offset: 1,
        ),
        [2, 4, 6, 8],
      );
      // Planar with padding; the last row is shorter than the stride.
      expect(
        packChromaPlane(
          Uint8List.fromList([1, 2, 9, 3]),
          width: 2,
          height: 2,
          rowStride: 3,
        ),
        [1, 2, 3, 128],
      );
    });
  });

  group('session', () {
    late Calibration c;
    late RecordingSession s;
    const tip = ImagePoint(640, 300);

    setUp(() {
      c = syntheticCalibration();
      final crop = CropRect.aroundBoard(c);
      Capture cap(
        int id, {
        CaptureLabel? label,
        List<Prediction> p = const [],
      }) => Capture(
        id: id,
        timestamp: DateTime.utc(2026, 12, 21, 18, 0, id),
        trigger: id == 2 ? CaptureTrigger.manual : CaptureTrigger.motion,
        crop: crop,
        sequence: id == 1 ? 'sequences/000001' : null,
        motionMillis: 120,
        longMotion: id == 4,
        predictions: p,
        label: label,
      );
      s = RecordingSession(meta(c), [
        cap(
          1,
          label: CaptureLabel(
            darts: [LabeledDart(field: DartField.parse('T20'), tip: tip)],
          ),
          p: [
            Prediction(
              method: 'classic',
              field: DartField.parse('S20'),
              tip: const ImagePoint(642, 301),
              confidence: 0.8,
              latencyMs: 400,
            ),
          ],
        ),
        cap(
          2,
          label: CaptureLabel(
            darts: [
              LabeledDart(
                field: DartField.parse('S5'),
                tip: tip,
                fieldCorrected: true,
              ),
              const LabeledDart(field: DartField.miss),
            ],
          ),
        ),
        cap(3), // not labelled yet
        cap(4, label: const CaptureLabel(removal: true)),
        cap(5, label: const CaptureLabel()), // false alarm
        cap(
          6,
          label: CaptureLabel(
            darts: [LabeledDart(field: DartField.parse('D16'), tip: tip)],
          ),
        ),
      ]);
    });

    test('JSON round trip and bookkeeping', () {
      final back = RecordingSession.fromJson(
        jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>,
      );
      expect(back.captures, hasLength(6));
      expect(back.nextId, 7);
      expect(back.labeledCount, 5);
      expect(back.meta.deviceModel, 'Testhandy');
      expect(back.meta.displayQuarterTurns, 1);
      final first = back.byId(1)!;
      expect(first.frameBefore, 'frames/000001_before.jpg');
      expect(first.frameAfter, 'frames/000001_after.jpg');
      expect(first.sequence, 'sequences/000001');
      expect(first.predictions.single.field, DartField.parse('S20'));
      expect(first.predictions.single.tip, const ImagePoint(642, 301));
      expect(first.label!.darts.single.tip, tip);
      expect(back.byId(2)!.trigger, CaptureTrigger.manual);
      expect(back.byId(2)!.label!.darts[0].fieldCorrected, isTrue);
      expect(back.byId(4)!.longMotion, isTrue);
      expect(back.byId(4)!.label!.removal, isTrue);
      expect(back.byId(5)!.label!.isEmpty, isTrue);
      expect(back.byId(99), isNull);
      expect(RecordingSession(meta(c)).nextId, 1);

      back.replace(back.byId(3)!.withLabel(const CaptureLabel(removal: true)));
      expect(back.byId(3)!.label!.removal, isTrue);
      expect(
        () => back.replace(
          Capture(
            id: 42,
            timestamp: DateTime.utc(2026),
            trigger: CaptureTrigger.manual,
            crop: const CropRect.full(1, 1),
          ),
        ),
        throwsArgumentError,
      );
    });

    test(
      'throws.jsonl: one line per dart, turn index restarts after pulling',
      () {
        final lines = s.throwLines();
        expect(lines.map((l) => l['id']), [1, 2, 2, 3, 6]);
        expect(lines.map((l) => l['dartIndexInTurn']), [1, 2, 3, 4, 1]);
        expect(lines.map((l) => l['dartInCapture']), [0, 0, 1, 0, 0]);
        final first = lines.first;
        expect(first['sessionId'], 's-2026-12-21-01');
        expect(first['frameAfter'], 'frames/000001_after.jpg');
        expect((first['predicted']! as Map)['field'], 'S20');
        final truth = first['groundTruth']! as Map;
        expect(truth['field'], 'T20');
        expect(truth['tipPx'], [640, 300]);
        expect(truth['source'], 'label');
        final mm = truth['tipMm']! as List;
        final expected = c.imageToBoard.toBoard(tip)!;
        expect(mm[0], closeTo(expected.x, 1e-9));
        expect((lines[2]['groundTruth']! as Map)['tipPx'], isNull);
        expect(lines[3]['groundTruth'], isNull); // unlabelled
        expect(lines[1]['trigger'], 'manual');
        expect(lines.first['sequence'], 'sequences/000001');
      },
    );

    test('export ZIP can be written and read back', () async {
      final dir = Directory.systemTemp.createTempSync('session');
      addTearDown(() => dir.deleteSync(recursive: true));
      final frames = Directory('${dir.path}/frames')..createSync();
      File('${frames.path}/000001_after.jpg').writeAsBytesSync([1, 2, 3]);
      final seq = [
        GrayFrame(
          width: 2,
          height: 1,
          bytes: Uint8List.fromList([1, 2]),
          timestampMicros: 10,
        ),
        GrayFrame(
          width: 2,
          height: 1,
          bytes: Uint8List.fromList([3, 4]),
          timestampMicros: 43,
        ),
      ];
      final seqDir = Directory('${dir.path}/sequences/000001')
        ..createSync(recursive: true);
      for (final MapEntry(:key, :value) in sequenceFiles(
        seq,
        metadata: {'id': 1},
      ).entries) {
        File('${seqDir.path}/$key').writeAsBytesSync(value);
      }
      final zip = File('${dir.path}/export.zip');
      await writeExportZip(s, dir, zip);

      final a = ExportArchive.read(zip);
      expect(a.meta.sessionId, 's-2026-12-21-01');
      expect(a.meta.calibration.points, hasLength(4));
      expect(a.session.captures, hasLength(6));
      expect(a.throws, hasLength(5));
      expect(a.file('frames/000001_after.jpg'), [1, 2, 3]);
      expect(a.sequenceFolders, ['sequences/000001']);
      final back = framesFromSequenceFiles(a.filesIn('sequences/000001'));
      expect(back.map((f) => f.timestampMicros), [10, 43]);
      expect(back.last.bytes, [3, 4]);
      expect(() => a.file('nope.txt'), throwsFormatException);
    });
  });
}
