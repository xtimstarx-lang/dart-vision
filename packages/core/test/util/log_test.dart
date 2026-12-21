import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

void main() {
  test('keeps the newest messages and formats them', () async {
    final log = Logger(capacity: 3, minLevel: LogLevel.info);
    final seen = <LogRecord>[];
    final sub = log.onRecord.listen(seen.add);
    log
      ..debug('t', 'ignored')
      ..info('camera', 'eins')
      ..warning('camera', 'zwei', 'Fehler X')
      ..error('vision', 'drei')
      ..info('camera', 'vier');
    await Future<void>.delayed(Duration.zero);
    expect(log.records.map((r) => r.message), ['zwei', 'drei', 'vier']);
    expect(seen, hasLength(4));
    expect(
      log.records.first.format(),
      matches(RegExp(r'^\d\d:\d\d:\d\d\.\d{3} W camera: zwei \(Fehler X\)$')),
    );
    log.clear();
    expect(log.records, isEmpty);
    await sub.cancel();
  });
}
