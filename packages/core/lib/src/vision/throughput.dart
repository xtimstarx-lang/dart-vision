import 'dart:collection';

/// Counts events (e.g. frames) per second over a sliding time window.
class RateMeter {
  /// Creates a meter averaging over [windowMicros].
  RateMeter({this.windowMicros = 2000000});

  /// Length of the averaging window in microseconds.
  final int windowMicros;

  final Queue<int> _times = Queue();

  /// Total number of events so far.
  int get total => _total;
  int _total = 0;

  /// Records an event at [timestampMicros].
  void tick(int timestampMicros) {
    _total++;
    _times.addLast(timestampMicros);
    while (_times.length > 1 && _times.first < timestampMicros - windowMicros) {
      _times.removeFirst();
    }
  }

  /// Events per second within the window (0 with fewer than two events).
  double get perSecond {
    if (_times.length < 2) return 0;
    final span = _times.last - _times.first;
    return span <= 0 ? 0 : (_times.length - 1) * 1e6 / span;
  }

  /// Clears everything.
  void reset() {
    _times.clear();
    _total = 0;
  }
}

/// Mean, 95th percentile and maximum of the last [capacity] durations.
class DurationStats {
  /// Creates statistics over the last [capacity] values.
  DurationStats({this.capacity = 120});

  /// How many recent values are kept.
  final int capacity;

  final Queue<int> _values = Queue();

  /// Number of values currently kept.
  int get count => _values.length;

  /// Adds a duration in microseconds.
  void add(int micros) {
    _values.addLast(micros);
    if (_values.length > capacity) _values.removeFirst();
  }

  /// Mean in microseconds (0 without values).
  double get mean => _values.isEmpty
      ? 0
      : _values.fold<int>(0, (a, b) => a + b) / _values.length;

  /// 95th percentile in microseconds (nearest rank; 0 without values).
  int get p95 {
    if (_values.isEmpty) return 0;
    final sorted = _values.toList()..sort();
    final rank = (0.95 * sorted.length).ceil() - 1;
    return sorted[rank.clamp(0, sorted.length - 1)];
  }

  /// Largest value in microseconds (0 without values).
  int get max => _values.isEmpty ? 0 : _values.reduce((a, b) => a > b ? a : b);

  /// Clears everything.
  void reset() => _values.clear();
}
