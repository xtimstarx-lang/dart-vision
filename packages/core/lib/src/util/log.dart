import 'dart:async';
import 'dart:collection';

/// Importance of a log message.
enum LogLevel {
  /// Details for debugging.
  debug,

  /// Normal events (camera started, calibration saved).
  info,

  /// Something unexpected that the app could handle.
  warning,

  /// Something failed.
  error,
}

/// One log message.
class LogRecord {
  /// Creates a record.
  const LogRecord({
    required this.time,
    required this.level,
    required this.tag,
    required this.message,
    this.error,
  });

  /// When it was logged.
  final DateTime time;

  /// Importance.
  final LogLevel level;

  /// Area of the app, e.g. `camera`.
  final String tag;

  /// The message.
  final String message;

  /// Attached error, if any.
  final Object? error;

  /// One line, e.g. `14:03:07.512 W camera: Kamera neu gestartet`.
  String format() {
    String two(int v) => v.toString().padLeft(2, '0');
    final ms = time.millisecond.toString().padLeft(3, '0');
    final level = this.level.name[0].toUpperCase();
    final err = error == null ? '' : ' ($error)';
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}.$ms '
        '$level $tag: $message$err';
  }
}

/// A small logger that keeps the last [capacity] messages in memory, so the
/// debug screen can show them. Used instead of `print`.
class Logger {
  /// Creates a logger.
  Logger({this.capacity = 500, this.minLevel = LogLevel.debug});

  /// How many messages are kept.
  final int capacity;

  /// Messages below this level are ignored.
  LogLevel minLevel;

  final Queue<LogRecord> _records = Queue();
  final StreamController<LogRecord> _controller = StreamController.broadcast();

  /// Kept messages, oldest first.
  List<LogRecord> get records => List.unmodifiable(_records);

  /// New messages as they arrive.
  Stream<LogRecord> get onRecord => _controller.stream;

  /// Logs a message.
  void log(LogLevel level, String tag, String message, [Object? error]) {
    if (level.index < minLevel.index) return;
    final record = LogRecord(
      time: DateTime.now(),
      level: level,
      tag: tag,
      message: message,
      error: error,
    );
    _records.addLast(record);
    if (_records.length > capacity) _records.removeFirst();
    _controller.add(record);
  }

  /// Logs at [LogLevel.debug].
  void debug(String tag, String message) => log(LogLevel.debug, tag, message);

  /// Logs at [LogLevel.info].
  void info(String tag, String message) => log(LogLevel.info, tag, message);

  /// Logs at [LogLevel.warning].
  void warning(String tag, String message, [Object? error]) =>
      log(LogLevel.warning, tag, message, error);

  /// Logs at [LogLevel.error].
  void error(String tag, String message, [Object? error]) =>
      log(LogLevel.error, tag, message, error);

  /// Removes all kept messages.
  void clear() => _records.clear();
}

/// The app-wide logger.
final Logger appLog = Logger();
