import 'package:dart_vision_core/dart_vision_core.dart';

/// The label being edited for one capture.
///
/// Tips are in pixels of the whole frame (sensor orientation); the field of
/// a tip comes from the session's calibration until the user picks another
/// one.
class LabelDraft {
  /// Starts from the capture's current label.
  LabelDraft(this.capture, this.calibration, {this.board = const Dartboard()})
    : darts = [...?capture.label?.darts];

  /// Most darts in one capture.
  static const maxDarts = 3;

  /// The capture.
  final Capture capture;

  /// Calibration of the session.
  final Calibration calibration;

  /// Board geometry for the fields.
  final Dartboard board;

  /// The new darts.
  final List<LabeledDart> darts;

  /// Whether another dart may be added.
  bool get canAdd => darts.length < maxDarts;

  /// The field at [tip] according to the calibration.
  DartField fieldAt(ImagePoint tip) {
    final p = calibration.imageToBoard.toBoard(tip);
    return p == null ? DartField.miss : board.fieldAt(p);
  }

  /// Adds a dart with its tip at [tip].
  void addTip(ImagePoint tip) {
    if (!canAdd) throw StateError('At most $maxDarts darts');
    darts.add(LabeledDart(field: fieldAt(tip), tip: tip));
  }

  /// Adds a dart that missed the board or bounced out (no tip).
  void addMiss() {
    if (!canAdd) throw StateError('At most $maxDarts darts');
    darts.add(const LabeledDart(field: DartField.miss));
  }

  /// Moves the tip of dart [i]; the field follows unless it was corrected.
  void moveTip(int i, ImagePoint tip) {
    final d = darts[i];
    darts[i] = LabeledDart(
      field: d.fieldCorrected ? d.field : fieldAt(tip),
      tip: tip,
      fieldCorrected: d.fieldCorrected,
    );
  }

  /// Sets the field of dart [i] by hand.
  void setField(int i, DartField field) {
    final d = darts[i];
    final computed = d.tip == null ? DartField.miss : fieldAt(d.tip!);
    darts[i] = LabeledDart(
      field: field,
      tip: d.tip,
      fieldCorrected: field != computed,
    );
  }

  /// Removes the last dart.
  void removeLast() {
    if (darts.isNotEmpty) darts.removeLast();
  }

  /// The label with the darts.
  CaptureLabel get dartsLabel => CaptureLabel(darts: List.unmodifiable(darts));
}

/// Short text for a capture's label: the fields, "pulled", "nothing new"
/// or `null` when not labelled yet.
String? labelSummary(
  CaptureLabel? label, {
  required String removal,
  required String nothing,
}) {
  if (label == null) return null;
  if (label.removal) return removal;
  if (label.isEmpty) return nothing;
  return label.darts.map((d) => d.field.label).join(', ');
}
