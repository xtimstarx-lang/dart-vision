import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dartvision_app/data/match_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late MatchRepository repo;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('matches');
    repo = MatchRepository(Directory('${dir.path}/matches'));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  StoredMatch match(DateTime at, List<String> darts) {
    var m = X01Match(X01Settings(players: ['Anna', 'Ben']));
    for (final d in darts) {
      m = m.throwField(DartField.parse(d));
    }
    return StoredMatch(
      id: 'm${at.microsecondsSinceEpoch}',
      createdAt: at,
      match: m,
    );
  }

  test('loads nothing before the first save', () async {
    expect(await repo.loadAll(), isEmpty);
    expect(await repo.latestUnfinished(), isNull);
  });

  test('saves and loads matches newest first', () async {
    final older = match(DateTime(2026, 12, 1), ['T20']);
    final newer = match(DateTime(2026, 12, 2), ['S5', 'D8']);
    await repo.save(older);
    await repo.save(newer);

    final all = await repo.loadAll();
    expect(all.map((m) => m.id), [newer.id, older.id]);
    expect(all.first.match.state.currentRemaining, 501 - 5 - 16);
    expect(all.first.createdAt, newer.createdAt);
    expect(
      dir.listSync(recursive: true).where((f) => f.path.endsWith('.tmp')),
      isEmpty,
    );
  });

  test('overwrites a match with the same id', () async {
    final m = match(DateTime(2026, 12, 1), ['T20']);
    await repo.save(m);
    await repo.save(m.withMatch(m.match.throwField(DartField.parse('T19'))));
    final all = await repo.loadAll();
    expect(all, hasLength(1));
    expect(all.single.match.state.currentRemaining, 501 - 60 - 57);
  });

  test('latestUnfinished skips finished and empty matches', () async {
    final empty = match(DateTime(2026, 12, 3), []);
    final running = match(DateTime(2026, 12, 2), ['T20']);
    await repo.save(empty);
    await repo.save(running);
    expect((await repo.latestUnfinished())!.id, running.id);
  });

  test('a damaged file is ignored', () async {
    await repo.save(match(DateTime(2026, 12, 1), ['T20']));
    File('${repo.directory.path}/broken.json').writeAsStringSync('{nope');
    expect(await repo.loadAll(), hasLength(1));
  });

  test('delete removes the file', () async {
    final m = match(DateTime(2026, 12, 1), ['T20']);
    await repo.save(m);
    await repo.delete(m.id);
    await repo.delete('does-not-exist');
    expect(await repo.loadAll(), isEmpty);
  });
}
