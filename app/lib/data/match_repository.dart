import 'dart:convert';
import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A match together with its storage metadata.
class StoredMatch {
  /// Creates a stored match.
  const StoredMatch({
    required this.id,
    required this.createdAt,
    required this.match,
  });

  /// Starts a new match now.
  factory StoredMatch.start(X01Settings settings, {DateTime? now}) {
    final t = now ?? DateTime.now();
    return StoredMatch(
      id: 'm${t.microsecondsSinceEpoch}',
      createdAt: t,
      match: X01Match(settings),
    );
  }

  /// Restores a stored match from [toJson].
  factory StoredMatch.fromJson(Map<String, Object?> json) => StoredMatch(
    id: json['id']! as String,
    createdAt: DateTime.parse(json['createdAt']! as String),
    match: X01Match.fromJson(json['match']! as Map<String, Object?>),
  );

  /// Unique id, also the file name.
  final String id;

  /// When the match started.
  final DateTime createdAt;

  /// The match itself.
  final X01Match match;

  /// Same metadata with a new match state.
  StoredMatch withMatch(X01Match m) =>
      StoredMatch(id: id, createdAt: createdAt, match: m);

  /// JSON representation.
  Map<String, Object?> toJson() => {
    'version': 1,
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'finished': match.isFinished,
    'match': match.toJson(),
  };
}

/// Stores matches as one JSON file each in [directory].
///
/// A match is fully described by its settings and event log, so JSON files
/// are enough for now; see docs/DECISIONS.md.
class MatchRepository {
  /// Creates a repository in [directory] (created on first save).
  MatchRepository(this.directory);

  /// Folder holding the match files.
  final Directory directory;

  File _file(String id) => File('${directory.path}/$id.json');

  /// Saves (or overwrites) [m]. Writes to a temporary file first so an app
  /// crash cannot leave a half-written match behind.
  Future<void> save(StoredMatch m) async {
    await directory.create(recursive: true);
    final tmp = File('${directory.path}/${m.id}.json.tmp');
    await tmp.writeAsString(jsonEncode(m.toJson()), flush: true);
    await tmp.rename(_file(m.id).path);
  }

  /// Loads all matches, newest first. Unreadable files are skipped.
  Future<List<StoredMatch>> loadAll() async {
    if (!await directory.exists()) return [];
    final result = <StoredMatch>[];
    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final json = jsonDecode(await entity.readAsString());
        result.add(StoredMatch.fromJson(json as Map<String, Object?>));
      } on Object {
        // A damaged file must not break the app; it is simply ignored.
      }
    }
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  /// The most recent unfinished match, if any.
  Future<StoredMatch?> latestUnfinished() async {
    for (final m in await loadAll()) {
      if (!m.match.isFinished && m.match.events.isNotEmpty) return m;
    }
    return null;
  }

  /// Deletes the match with [id].
  Future<void> delete(String id) async {
    final f = _file(id);
    if (await f.exists()) await f.delete();
  }
}

/// The match repository; overridden in `main` with the app's documents
/// folder and in tests with a temporary folder.
final matchRepositoryProvider = Provider<MatchRepository>(
  (ref) => throw UnimplementedError('matchRepositoryProvider not overridden'),
);

/// All stored matches, newest first.
final storedMatchesProvider = FutureProvider<List<StoredMatch>>(
  (ref) => ref.watch(matchRepositoryProvider).loadAll(),
);
