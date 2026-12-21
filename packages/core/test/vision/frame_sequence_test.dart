import 'dart:io';
import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

import 'synthetic.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('sequence'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('PGM round trip keeps pixels and timestamp, removes padding', () {
    final f = GrayFrame(
      width: 3,
      height: 2,
      stride: 4,
      bytes: Uint8List.fromList([1, 2, 3, 0, 4, 5, 6]),
      timestampMicros: 123456,
    );
    final back = decodePgm(encodePgm(f));
    expect(back.bytes, [1, 2, 3, 4, 5, 6]);
    expect([back.width, back.height], [3, 2]);
    expect(back.timestampMicros, 123456);
  });

  test('PGM from other tools without timestamp comment', () {
    final data = Uint8List.fromList([
      ...'P5 2 1\n# made elsewhere\n255\n'.codeUnits,
      7,
      8,
    ]);
    final f = decodePgm(data, timestampMicros: 5);
    expect(f.bytes, [7, 8]);
    expect(f.timestampMicros, 5);
  });

  test('broken PGM files are rejected', () {
    Uint8List b(String s) => Uint8List.fromList(s.codeUnits);
    expect(() => decodePgm(b('P2 1 1 255 7')), throwsFormatException);
    expect(() => decodePgm(b('P5 1 1 65535\n00')), throwsFormatException);
    expect(() => decodePgm(b('P5 2 2 255\n12')), throwsFormatException);
    expect(() => decodePgm(b('P5 2')), throwsFormatException);
  });

  test('a written sequence plays back identically', () async {
    final scene = SyntheticScene(width: 64, height: 48);
    final frames = [
      for (var i = 0; i < 5; i++)
        scene.frame(
          timestampMicros: at30fps(i),
          rects: [(i * 5, 10, 8, 8, 255)],
        ),
    ];
    final writer = SequenceWriter(dir, metadata: {'note': 'synthetic'});
    for (final f in frames) {
      await writer.add(f);
    }
    await writer.close();
    expect(writer.length, 5);

    final source = SequenceFrameSource(dir);
    expect(await source.metadata, {'note': 'synthetic'});
    final back = await source.frames.toList();
    expect(back, hasLength(5));
    for (var i = 0; i < 5; i++) {
      expect(back[i].bytes, frames[i].bytes);
      expect(back[i].timestampMicros, frames[i].timestampMicros);
    }
  });

  test('real-time playback waits between frames', () async {
    final writer = SequenceWriter(dir);
    await writer.add(GrayFrame.filled(4, 4, 1, timestampMicros: 0));
    await writer.add(GrayFrame.filled(4, 4, 2, timestampMicros: 60000));
    await writer.close();
    final watch = Stopwatch()..start();
    final frames = await SequenceFrameSource(
      dir,
      realTime: true,
    ).frames.toList();
    expect(frames, hasLength(2));
    expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(55));
  });
}
