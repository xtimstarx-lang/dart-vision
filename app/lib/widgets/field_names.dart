import 'package:dart_vision_core/dart_vision_core.dart';

import '../l10n/app_localizations.dart';

/// Long, localised name of a field, e.g. „Triple 20“ (for screens and speech).
String fieldName(AppLocalizations l10n, DartField field) => switch (field) {
  MissField() => l10n.fieldMiss,
  BullField() => l10n.fieldBull,
  OuterBullField() => l10n.fieldOuterBull,
  SingleField(:final number) => l10n.fieldSingle(number),
  DoubleField(:final number) => l10n.fieldDouble(number),
  TripleField(:final number) => l10n.fieldTriple(number),
};
