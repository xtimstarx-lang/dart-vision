import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps the recording sessions: per session a folder with `session.json`,
/// the pictures in `frames/` and the gray sequences in `sequences/` (the
/// same layout as inside the export ZIP).
abstract class RecordingStore {
  /// All sessions, newest first.
  Future<List<RecordingSession>> list();

  /// The session with [id], or `null`.
  Future<RecordingSession?> load(String id);

  /// Saves the session's `session.json`.
  Future<void> save(RecordingSession session);

  /// Writes a file of a session, e.g. `frames/000001_after.jpg`.
  Future<void> writeFile(String sessionId, String path, Uint8List bytes);

  /// Reads a file of a session, `null` if it does not exist.
  Future<Uint8List?> readFile(String sessionId, String path);

  /// Deletes files of a session (e.g. of a deleted capture).
  Future<void> deleteFiles(String sessionId, List<String> paths);

  /// Deletes a session with all its files.
  Future<void> delete(String sessionId);

  /// Writes the export ZIP named [fileName] and returns its path.
  Future<String> exportZip(RecordingSession session, String fileName);

  /// Writes a file for sharing (e.g. a CSV) and returns its path.
  Future<String> writeShareFile(String fileName, Uint8List bytes);
}

/// [RecordingStore] on the phone's file system.
class FileRecordingStore implements RecordingStore {
  /// Stores sessions below [root]; files to share go to [shareDir].
  FileRecordingStore(this.root, this.shareDir);

  /// Folder of all sessions.
  final Directory root;

  /// Folder for export files (cleared before each export).
  final Directory shareDir;

  Directory _dir(String id) => Directory('${root.path}/$id');

  @override
  Future<List<RecordingSession>> list() async {
    if (!await root.exists()) return [];
    final sessions = <RecordingSession>[];
    await for (final e in root.list()) {
      if (e is! Directory) continue;
      final s = await load(e.uri.pathSegments.where((p) => p.isNotEmpty).last);
      if (s != null) sessions.add(s);
    }
    sessions.sort((a, b) => b.meta.createdAt.compareTo(a.meta.createdAt));
    return sessions;
  }

  @override
  Future<RecordingSession?> load(String id) async {
    final f = File('${_dir(id).path}/session.json');
    if (!await f.exists()) return null;
    try {
      return RecordingSession.fromJson(
        jsonDecode(await f.readAsString()) as Map<String, Object?>,
      );
    } on Object catch (e) {
      appLog.warning('recording', 'Sitzung $id unlesbar', e);
      return null;
    }
  }

  @override
  Future<void> save(RecordingSession session) async {
    final dir = _dir(session.meta.sessionId);
    await dir.create(recursive: true);
    final tmp = File('${dir.path}/session.json.tmp');
    await tmp.writeAsString(jsonEncode(session.toJson()), flush: true);
    await tmp.rename('${dir.path}/session.json');
  }

  @override
  Future<void> writeFile(String sessionId, String path, Uint8List bytes) async {
    final f = File('${_dir(sessionId).path}/$path');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<Uint8List?> readFile(String sessionId, String path) async {
    final f = File('${_dir(sessionId).path}/$path');
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> deleteFiles(String sessionId, List<String> paths) async {
    for (final p in paths) {
      final e = FileSystemEntity.typeSync('${_dir(sessionId).path}/$p');
      if (e == FileSystemEntityType.notFound) continue;
      await (e == FileSystemEntityType.directory
              ? Directory('${_dir(sessionId).path}/$p')
              : File('${_dir(sessionId).path}/$p'))
          .delete(recursive: true);
    }
  }

  @override
  Future<void> delete(String sessionId) async {
    final dir = _dir(sessionId);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<void> _freshShareDir() async {
    if (await shareDir.exists()) await shareDir.delete(recursive: true);
    await shareDir.create(recursive: true);
  }

  @override
  Future<String> exportZip(RecordingSession session, String fileName) async {
    await _freshShareDir();
    final out = File('${shareDir.path}/$fileName');
    await writeExportZip(session, _dir(session.meta.sessionId), out);
    return out.path;
  }

  @override
  Future<String> writeShareFile(String fileName, Uint8List bytes) async {
    await shareDir.create(recursive: true);
    final out = File('${shareDir.path}/$fileName');
    await out.writeAsBytes(bytes, flush: true);
    return out.path;
  }
}

/// Session id for a new session started at [now]: `s-YYYY-MM-DD-NN`, NN
/// counting the sessions of that day.
String nextSessionId(DateTime now, Iterable<String> existing) {
  String two(int v) => v.toString().padLeft(2, '0');
  final day = 's-${now.year}-${two(now.month)}-${two(now.day)}';
  var n = 1;
  while (existing.contains('$day-${two(n)}')) {
    n++;
  }
  return '$day-${two(n)}';
}

/// File name of an export: `dartvision_export_<date>_<time>.zip`.
String exportFileName(DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'dartvision_export_${now.year}-${two(now.month)}-${two(now.day)}'
      '_${two(now.hour)}${two(now.minute)}${two(now.second)}.zip';
}

/// The recording store; overridden in `main` and in tests.
final recordingStoreProvider = Provider<RecordingStore>(
  (ref) => throw UnimplementedError('recordingStoreProvider not overridden'),
);

/// All recording sessions, newest first.
final recordingSessionsProvider = FutureProvider<List<RecordingSession>>(
  (ref) => ref.watch(recordingStoreProvider).list(),
);

/// One recording session by id (`null` if it does not exist).
final recordingSessionProvider =
    FutureProvider.family<RecordingSession?, String>(
      (ref, id) => ref.watch(recordingStoreProvider).load(id),
    );
