import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'board_canvas_mapping.dart';
import 'dartboard_painter.dart';

/// Called when the user taps the board.
typedef DartboardTapCallback = void Function(BoardHit hit);

/// An interactive dartboard: tapping a field reports what it scores.
///
/// The tap is converted to board millimetres and scored with the same core
/// [Dartboard] that later scores detected darts, so manual input and camera
/// detection can never disagree about the geometry.
class DartboardInput extends StatelessWidget {
  /// Creates an interactive board.
  const DartboardInput({
    super.key,
    this.onHit,
    this.board = const Dartboard(),
    this.highlighted = const {},
    this.markers = const [],
  });

  /// Tap callback; `null` makes the board read-only.
  final DartboardTapCallback? onHit;

  /// Scoring geometry.
  final Dartboard board;

  /// Fields shown highlighted.
  final Set<DartField> highlighted;

  /// Points (mm) drawn as markers.
  final List<BoardPoint> markers;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final mapping = BoardCanvasMapping(size);
          return Semantics(
            label: AppLocalizations.of(context).boardSemanticsLabel,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: onHit == null
                  ? null
                  : (details) {
                      final p = mapping.toBoard(details.localPosition);
                      if (p.radius > mapping.displayRadiusMm) return;
                      onHit!(board.hitAt(p));
                    },
              child: CustomPaint(
                size: size,
                painter: DartboardPainter(
                  spec: board.spec,
                  highlighted: highlighted,
                  markers: markers,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
