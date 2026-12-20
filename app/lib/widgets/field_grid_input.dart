import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';

/// Quick entry: choose Single/Double/Triple, then tap a number. 25, Bull and
/// Miss are always one tap. The multiplier falls back to Single after each
/// dart, like on a scoring machine.
class FieldGridInput extends StatefulWidget {
  /// Creates the grid.
  const FieldGridInput({super.key, required this.onField});

  /// Called with the chosen field.
  final ValueChanged<DartField> onField;

  @override
  State<FieldGridInput> createState() => _FieldGridInputState();
}

enum _Multiplier { single, double, triple }

class _FieldGridInputState extends State<FieldGridInput> {
  _Multiplier _multiplier = _Multiplier.single;

  void _emit(DartField f) {
    widget.onField(f);
    setState(() => _multiplier = _Multiplier.single);
  }

  DartField _number(int n) => switch (_multiplier) {
    _Multiplier.single => SingleField(n),
    _Multiplier.double => DoubleField(n),
    _Multiplier.triple => TripleField(n),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget key(
      String label,
      VoidCallback onTap, {
      Key? k,
      bool tonal = false,
    }) => Padding(
      padding: const EdgeInsets.all(2),
      child: tonal
          ? FilledButton.tonal(key: k, onPressed: onTap, child: Text(label))
          : OutlinedButton(
              key: k,
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 44),
              ),
              onPressed: onTap,
              child: Text(label),
            ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SegmentedButton<_Multiplier>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: _Multiplier.single,
              label: Text(l10n.gridSingle, key: const Key('gridSingle')),
            ),
            ButtonSegment(
              value: _Multiplier.double,
              label: Text(l10n.gridDouble, key: const Key('gridDouble')),
            ),
            ButtonSegment(
              value: _Multiplier.triple,
              label: Text(l10n.gridTriple, key: const Key('gridTriple')),
            ),
          ],
          selected: {_multiplier},
          onSelectionChanged: (s) => setState(() => _multiplier = s.first),
        ),
        const SizedBox(height: 6),
        for (var row = 0; row < 4; row++)
          Row(
            children: [
              for (var col = 1; col <= 5; col++)
                Expanded(
                  child: key(
                    '${row * 5 + col}',
                    () => _emit(_number(row * 5 + col)),
                    k: Key('grid${row * 5 + col}'),
                  ),
                ),
            ],
          ),
        Row(
          children: [
            Expanded(
              child: key(
                '25',
                () => _emit(DartField.outerBull),
                k: const Key('grid25'),
                tonal: true,
              ),
            ),
            Expanded(
              child: key(
                l10n.fieldBull,
                () => _emit(DartField.bull),
                k: const Key('gridBull'),
                tonal: true,
              ),
            ),
            Expanded(
              child: key(
                l10n.gameMiss,
                () => _emit(DartField.miss),
                k: const Key('gridMiss'),
                tonal: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
