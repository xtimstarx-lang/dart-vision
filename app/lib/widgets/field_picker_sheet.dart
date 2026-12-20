import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:material_ui/material_ui.dart';

import 'dartboard_input.dart';
import 'field_grid_input.dart';

/// Shows a bottom sheet to pick a field (for corrections). Returns `null`
/// when dismissed.
Future<DartField?> showFieldPicker(
  BuildContext context, {
  required String title,
  DartField? current,
}) {
  return showModalBottomSheet<DartField>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final maxBoard = MediaQuery.sizeOf(context).height * 0.38;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxBoard),
                child: DartboardInput(
                  highlighted: current == null ? const {} : {current},
                  onHit: (hit) => Navigator.of(context).pop(hit.field),
                ),
              ),
              const SizedBox(height: 8),
              FieldGridInput(onField: (f) => Navigator.of(context).pop(f)),
            ],
          ),
        ),
      );
    },
  );
}
