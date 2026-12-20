import '../board/board_point.dart';
import '../board/dart_field.dart';

/// Where a dart's score came from.
enum DartSource {
  /// Entered by hand (virtual board or grid).
  manual,

  /// Classic image processing (difference image).
  classic,

  /// Machine-learning model.
  ml,

  /// Classic and ML combined.
  combined,
}

/// Something that happened in a match. The match state is always computed
/// from the list of events, which makes undo and corrections simple: undo
/// removes the last event, a correction replaces one.
sealed class GameEvent {
  const GameEvent();

  /// Restores an event from [toJson].
  factory GameEvent.fromJson(Map<String, Object?> json) =>
      switch (json['type']) {
        'dart' => DartThrown(
          DartField.parse(json['field']! as String),
          source: DartSource.values.byName(json['source']! as String),
          confidence: (json['confidence'] as num?)?.toDouble(),
          point: json['x'] == null
              ? null
              : BoardPoint(
                  (json['x']! as num).toDouble(),
                  (json['y']! as num).toDouble(),
                ),
        ),
        'endTurn' => TurnEnded(auto: json['auto'] == true),
        _ => throw FormatException('Unknown game event', json),
      };

  /// JSON representation.
  Map<String, Object?> toJson();
}

/// One dart was thrown and scored [field].
final class DartThrown extends GameEvent {
  /// Creates the event.
  const DartThrown(
    this.field, {
    this.source = DartSource.manual,
    this.confidence,
    this.point,
  });

  /// Field the dart scored.
  final DartField field;

  /// How the score was determined.
  final DartSource source;

  /// Detection confidence 0–1, `null` for manual input.
  final double? confidence;

  /// Where the dart hit in board millimetres, if known.
  final BoardPoint? point;

  /// Copy with a different field, e.g. after a manual correction.
  DartThrown corrected(DartField newField) =>
      DartThrown(newField, source: DartSource.manual, point: point);

  @override
  Map<String, Object?> toJson() => {
    'type': 'dart',
    'field': field.label,
    'source': source.name,
    if (confidence != null) 'confidence': confidence,
    if (point != null) 'x': point!.x,
    if (point != null) 'y': point!.y,
  };
}

/// Marks the end of a turn. Every turn in the event log ends with one, so
/// the turn structure stays fixed even when a dart is corrected later.
///
/// * [auto] `true`: the match ended the turn itself (third dart, bust or
///   checkout). Undo removes it together with the dart before it.
/// * [auto] `false`: the player ended the turn early. Darts not entered count
///   as thrown misses (thrown, but no score or bounced out).
///
/// After a correction a turn may contain darts after a bust or checkout;
/// those were physically thrown but do not count and are marked void.
final class TurnEnded extends GameEvent {
  /// Creates the event.
  const TurnEnded({this.auto = false});

  /// Whether the match ended the turn automatically.
  final bool auto;

  @override
  Map<String, Object?> toJson() => {'type': 'endTurn', 'auto': auto};
}
