import 'dart:io';
import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dartvision_app/data/recording_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/recording_test.dart' show fixtureCapture, fixtureSession;

void main() {
  late Directory dir;
  late FileRecordingStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('recordings_');
    store = FileRecordingStore(
      Directory('${dir.path}/recordings'),
      Directory('${dir.path}/share'),
    );
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('sessions, files and the export ZIP on disk', () async {
    expect(await store.list(), isEmpty);
    expect(await store.load('nope'), isNull);

    final older = fixtureSession([], id: 's-2026-12-20-01');
    final session = fixtureSession([
      fixtureCapture(
        1,
        label: const CaptureLabel(
          darts: [
            LabeledDart(field: TripleField(20), tip: ImagePoint(160, 44)),
          ],
        ),
      ),
      fixtureCapture(2),
    ]);
    await store.save(
      RecordingSession(
        SessionMeta.fromJson({
          ...older.meta.toJson(),
          'createdAt': '2026-12-20T18:00:00.000Z',
        }),
      ),
    );
    await store.save(session);
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 1, 2, 3]);
    await store.writeFile(
      session.meta.sessionId,
      'frames/000001_after.jpg',
      jpeg,
    );
    await store.writeFile(
      session.meta.sessionId,
      'frames/000001_before.jpg',
      jpeg,
    );
    final seq = sequenceFiles([
      GrayFrame(width: 4, height: 2, bytes: Uint8List(8), timestampMicros: 0),
    ]);
    for (final MapEntry(:key, :value) in seq.entries) {
      await store.writeFile(
        session.meta.sessionId,
        'sequences/000001/$key',
        value,
      );
    }

    final listed = await store.list();
    expect(listed.map((s) => s.meta.sessionId), [
      's-2026-12-21-01',
      's-2026-12-20-01',
    ]);
    expect(
      await store.readFile(session.meta.sessionId, 'frames/000001_after.jpg'),
      jpeg,
    );
    expect(await store.readFile(session.meta.sessionId, 'missing.jpg'), isNull);

    // A broken session file is skipped with a warning.
    Directory('${dir.path}/recordings/broken').createSync();
    File('${dir.path}/recordings/broken/session.json').writeAsStringSync('{');
    File('${dir.path}/recordings/stray.txt').writeAsStringSync('x');
    expect(await store.list(), hasLength(2));

    final path = await store.exportZip(session, 'export.zip');
    expect(path, '${dir.path}/share/export.zip');
    final zip = ExportArchive.read(File(path));
    expect(zip.meta.sessionId, 's-2026-12-21-01');
    expect(zip.session.captures, hasLength(2));
    // One line per labelled dart, plus one without truth per open capture.
    expect(zip.throws, hasLength(2));
    expect(zip.throws.last['groundTruth'], isNull);
    expect(zip.file('frames/000001_after.jpg'), jpeg);
    expect(zip.sequenceFolders, ['sequences/000001']);

    final csv = await store.writeShareFile(
      'a.csv',
      Uint8List.fromList([65, 10]),
    );
    expect(File(csv).readAsStringSync(), 'A\n');
    // A new export clears earlier share files.
    await store.exportZip(session, 'export2.zip');
    expect(File(csv).existsSync(), isFalse);

    await store.deleteFiles(session.meta.sessionId, [
      'frames/000001_before.jpg',
      'sequences/000001',
      'frames/gone.jpg',
    ]);
    expect(
      await store.readFile(session.meta.sessionId, 'frames/000001_before.jpg'),
      isNull,
    );
    expect(
      Directory(
        '${dir.path}/recordings/${session.meta.sessionId}/sequences/000001',
      ).existsSync(),
      isFalse,
    );

    await store.delete(session.meta.sessionId);
    await store.delete(session.meta.sessionId); // twice is fine
    expect((await store.list()).map((s) => s.meta.sessionId), [
      's-2026-12-20-01',
    ]);
  });

  test('session ids count per day, export names carry date and time', () {
    final now = DateTime(2026, 12, 21, 9, 5, 7);
    expect(nextSessionId(now, []), 's-2026-12-21-01');
    expect(
      nextSessionId(now, [
        's-2026-12-21-01',
        's-2026-12-21-02',
        's-2026-12-20-03',
      ]),
      's-2026-12-21-03',
    );
    expect(exportFileName(now), 'dartvision_export_2026-12-21_090507.zip');
  });
}
