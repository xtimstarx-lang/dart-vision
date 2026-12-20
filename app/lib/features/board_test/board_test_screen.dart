import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../widgets/dartboard_input.dart';
import '../../widgets/field_names.dart';

/// Lets the user tap the virtual board and shows what each tap scores.
///
/// Acceptance check for milestone 1 on a real phone, and later the basis of
/// the manual input and correction screens.
class BoardTestScreen extends StatefulWidget {
  /// Creates the screen.
  const BoardTestScreen({super.key});

  @override
  State<BoardTestScreen> createState() => _BoardTestScreenState();
}

class _BoardTestScreenState extends State<BoardTestScreen> {
  static const _board = Dartboard();
  BoardHit? _last;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final hit = _last;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.boardTestTitle)),
      body: SafeArea(
        child: OrientationBuilder(
          builder: (context, orientation) {
            final boardWidget = Padding(
              padding: const EdgeInsets.all(12),
              child: DartboardInput(
                board: _board,
                highlighted: hit == null ? const {} : {hit.field},
                markers: hit == null ? const [] : [hit.point],
                onHit: (h) => setState(() => _last = h),
              ),
            );
            final info = Padding(
              padding: const EdgeInsets.all(16),
              child: hit == null
                  ? Text(l10n.boardTestHint, style: theme.textTheme.titleMedium)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.boardTestResult(
                            fieldName(l10n, hit.field),
                            hit.field.points,
                          ),
                          key: const Key('boardTestResult'),
                          style: theme.textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.boardTestPosition(
                            hit.point.x.toStringAsFixed(1),
                            hit.point.y.toStringAsFixed(1),
                            _board
                                .distanceToNearestBoundary(hit.point)
                                .toStringAsFixed(1),
                          ),
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
            );
            return orientation == Orientation.portrait
                ? Column(
                    children: [
                      Expanded(child: Center(child: boardWidget)),
                      info,
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: Center(child: boardWidget)),
                      Expanded(child: Center(child: info)),
                    ],
                  );
          },
        ),
      ),
    );
  }
}
