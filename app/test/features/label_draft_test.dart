import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dartvision_app/features/recording/label_draft.dart';
import 'package:dartvision_app/features/recording/label_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'recording_test.dart' show at, fixtureCapture, testCalibration;

void main() {
  test('label draft: fields follow the tips until corrected', () {
    final draft = LabelDraft(fixtureCapture(1), testCalibration());
    expect(draft.darts, isEmpty);
    expect(draft.fieldAt(at(103, 0)), const TripleField(20));
    expect(draft.fieldAt(at(200, 0)), DartField.miss);

    draft.addTip(at(103, 0));
    expect(draft.darts.single.field, const TripleField(20));
    draft.moveTip(0, at(130, 0));
    expect(draft.darts.single.field, const SingleField(20));
    expect(draft.darts.single.fieldCorrected, isFalse);

    draft.setField(0, const DoubleField(20));
    expect(draft.darts.single.fieldCorrected, isTrue);
    // A corrected field stays when the tip moves.
    draft.moveTip(0, at(103, 0));
    expect(draft.darts.single.field, const DoubleField(20));
    // Picking the computed field again is no correction.
    draft.setField(0, const TripleField(20));
    expect(draft.darts.single.fieldCorrected, isFalse);

    draft
      ..addMiss()
      ..addTip(at(5, 0));
    expect(draft.canAdd, isFalse);
    expect(() => draft.addMiss(), throwsStateError);
    expect(() => draft.addTip(at(5, 0)), throwsStateError);
    expect(draft.dartsLabel.darts.map((d) => d.field.label), [
      'T20',
      'Miss',
      'Bull',
    ]);
    // A miss has no tip; correcting it compares with "miss".
    draft.setField(1, const SingleField(5));
    expect(draft.darts[1].fieldCorrected, isTrue);

    draft
      ..removeLast()
      ..removeLast()
      ..removeLast()
      ..removeLast(); // empty: nothing happens
    expect(draft.darts, isEmpty);

    // It starts from a stored label.
    final again = LabelDraft(
      fixtureCapture(1, label: draft.dartsLabel),
      testCalibration(),
    );
    expect(again.darts, isEmpty);
    final labelled = LabelDraft(
      fixtureCapture(
        2,
        label: const CaptureLabel(darts: [LabeledDart(field: DartField.bull)]),
      ),
      testCalibration(),
    );
    expect(labelled.darts.single.field, DartField.bull);
  });

  test('label summaries', () {
    String? s(CaptureLabel? l) =>
        labelSummary(l, removal: 'gezogen', nothing: 'nichts');
    expect(s(null), isNull);
    expect(s(const CaptureLabel(removal: true)), 'gezogen');
    expect(s(const CaptureLabel()), 'nichts');
    expect(
      s(
        const CaptureLabel(
          darts: [
            LabeledDart(field: TripleField(20)),
            LabeledDart(field: DartField.miss),
          ],
        ),
      ),
      'T20, Miss',
    );
  });

  test('wires shifted into a crop', () {
    const wires = WireModel(
      rings: [
        [ImagePoint(10, 10), ImagePoint(20, 10)],
      ],
      spokes: [(ImagePoint(0, 0), ImagePoint(5, 5))],
      labels: {20: ImagePoint(15, 2)},
    );
    final moved = shiftWires(wires, -10, 2);
    expect(moved.rings.single, const [ImagePoint(0, 12), ImagePoint(10, 12)]);
    expect(moved.spokes.single, (
      const ImagePoint(-10, 2),
      const ImagePoint(-5, 7),
    ));
    expect(moved.labels[20], const ImagePoint(5, 4));
  });
}
