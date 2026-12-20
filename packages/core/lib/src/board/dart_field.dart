import 'board_spec.dart';

/// A scoring field of the dartboard: what a single dart scored.
///
/// There are 62 scoring fields (20 singles, 20 doubles, 20 triples, outer
/// bull, bull) plus [MissField]. Inner and outer single areas of a segment are
/// the same field; the geometric distinction lives in `BoardRegion`.
sealed class DartField {
  const DartField();

  /// A dart that scored nothing (outside the double ring or bounced out).
  static const DartField miss = MissField();

  /// The outer bull (25 points).
  static const DartField outerBull = OuterBullField();

  /// The bull / bullseye (50 points, counts as a double).
  static const DartField bull = BullField();

  /// Single field of [segment] (1–20).
  static DartField singleOf(int segment) => SingleField(segment);

  /// Double field of [segment] (1–20).
  static DartField doubleOf(int segment) => DoubleField(segment);

  /// Triple field of [segment] (1–20).
  static DartField tripleOf(int segment) => TripleField(segment);

  /// All 62 scoring fields (without [miss]), ordered singles, doubles,
  /// triples (each 1–20), then outer bull and bull.
  static final List<DartField> allScoring = List.unmodifiable(<DartField>[
    for (var n = 1; n <= 20; n++) SingleField(n),
    for (var n = 1; n <= 20; n++) DoubleField(n),
    for (var n = 1; n <= 20; n++) TripleField(n),
    const OuterBullField(),
    const BullField(),
  ]);

  /// Parses a label such as `S20`, `D16`, `T19`, `25`, `Bull` or `Miss`.
  ///
  /// Case-insensitive. Also accepts `SB`/`OB` for the outer bull, `50`/`DB`/
  /// `D25` for the bull and `0`/`M` for a miss. Throws a [FormatException]
  /// for anything else.
  static DartField parse(String label) {
    final s = label.trim().toUpperCase();
    switch (s) {
      case 'MISS' || 'M' || '0':
        return miss;
      case '25' || 'SB' || 'OB' || 'OUTERBULL' || 'S25':
        return outerBull;
      case 'BULL' || '50' || 'DB' || 'D25' || 'BULLSEYE':
        return bull;
    }
    final match = RegExp(r'^([SDT])(\d{1,2})$').firstMatch(s);
    if (match != null) {
      final n = int.parse(match.group(2)!);
      if (n >= 1 && n <= 20) {
        return switch (match.group(1)!) {
          'S' => SingleField(n),
          'D' => DoubleField(n),
          _ => TripleField(n),
        };
      }
    }
    throw FormatException('Unknown dart field label', label);
  }

  /// Points scored by this field.
  int get points;

  /// Whether this field ends a leg under double-out (doubles and the bull).
  bool get isDouble => false;

  /// Whether this is a triple field.
  bool get isTriple => false;

  /// Segment number 1–20, or `null` for bulls and misses.
  int? get segment => null;

  /// Short label: `S20`, `D16`, `T19`, `25`, `Bull` or `Miss`.
  String get label;

  @override
  String toString() => label;
}

/// Base class for the three fields that belong to a numbered segment.
sealed class SegmentField extends DartField {
  const SegmentField(this.number)
    : assert(number >= 1 && number <= 20, 'Segment must be 1–20');

  /// Segment number 1–20.
  final int number;

  /// Score multiplier: 1, 2 or 3.
  int get multiplier;

  @override
  int get segment => number;

  @override
  int get points => number * multiplier;

  /// Index of the segment in [BoardSpec.segmentOrder] (0 = the 20 at top).
  int get orderIndex => BoardSpec.segmentOrder.indexOf(number);

  @override
  bool operator ==(Object other) =>
      other is SegmentField &&
      other.runtimeType == runtimeType &&
      other.number == number;

  @override
  int get hashCode => Object.hash(runtimeType, number);
}

/// Single field of a segment (inner or outer single area).
final class SingleField extends SegmentField {
  /// Creates the single field of segment [number].
  const SingleField(super.number);

  @override
  int get multiplier => 1;

  @override
  String get label => 'S$number';
}

/// Double ring field of a segment.
final class DoubleField extends SegmentField {
  /// Creates the double field of segment [number].
  const DoubleField(super.number);

  @override
  int get multiplier => 2;

  @override
  bool get isDouble => true;

  @override
  String get label => 'D$number';
}

/// Triple ring field of a segment.
final class TripleField extends SegmentField {
  /// Creates the triple field of segment [number].
  const TripleField(super.number);

  @override
  int get multiplier => 3;

  @override
  bool get isTriple => true;

  @override
  String get label => 'T$number';
}

/// The outer bull, 25 points.
final class OuterBullField extends DartField {
  /// Creates the outer bull field. Prefer [DartField.outerBull].
  const OuterBullField();

  @override
  int get points => 25;

  @override
  String get label => '25';

  @override
  bool operator ==(Object other) => other is OuterBullField;

  @override
  int get hashCode => 25;
}

/// The bull (bullseye), 50 points; counts as a double for checkouts.
final class BullField extends DartField {
  /// Creates the bull field. Prefer [DartField.bull].
  const BullField();

  @override
  int get points => 50;

  @override
  bool get isDouble => true;

  @override
  String get label => 'Bull';

  @override
  bool operator ==(Object other) => other is BullField;

  @override
  int get hashCode => 50;
}

/// A dart that scored nothing.
final class MissField extends DartField {
  /// Creates the miss field. Prefer [DartField.miss].
  const MissField();

  @override
  int get points => 0;

  @override
  String get label => 'Miss';

  @override
  bool operator ==(Object other) => other is MissField;

  @override
  int get hashCode => 0;
}
