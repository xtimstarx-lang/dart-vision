import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dartvision_app/l10n/app_localizations.dart';
import 'package:dartvision_app/widgets/board_canvas_mapping.dart';
import 'package:dartvision_app/widgets/dartboard_input.dart';
import 'package:dartvision_app/widgets/dartboard_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _boardSize = 400.0;

Widget _host(Widget child) => MaterialApp(
  locale: const Locale('de'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: Center(
      child: SizedBox(width: _boardSize, height: _boardSize, child: child),
    ),
  ),
);

void main() {
  const board = Dartboard();

  testWidgets('tapping the centre of every field reports that field', (
    tester,
  ) async {
    final hits = <DartField>[];
    await tester.pumpWidget(
      _host(DartboardInput(onHit: (h) => hits.add(h.field))),
    );

    final boardBox = tester.getRect(find.byType(DartboardInput));
    final mapping = BoardCanvasMapping(boardBox.size);

    // Bull, outer bull and every triple, double and single.
    for (final field in DartField.allScoring) {
      final local = mapping.toCanvas(board.centerOf(field));
      await tester.tapAt(boardBox.topLeft + local);
      await tester.pump();
      expect(hits.last, field, reason: 'tap on $field');
    }
    expect(hits, hasLength(62));
  });

  testWidgets('tapping the number ring is a miss', (tester) async {
    DartField? last;
    await tester.pumpWidget(
      _host(DartboardInput(onHit: (h) => last = h.field)),
    );
    final boardBox = tester.getRect(find.byType(DartboardInput));
    final mapping = BoardCanvasMapping(boardBox.size);
    await tester.tapAt(
      boardBox.topLeft + mapping.toCanvas(BoardPoint.polar(200, 0)),
    );
    expect(last, DartField.miss);
  });

  test('mapping round-trips board points', () {
    final m = BoardCanvasMapping(const Size(300, 500));
    const p = BoardPoint(-42.5, 117.25);
    final back = m.toBoard(m.toCanvas(p));
    expect(back.x, closeTo(p.x, 1e-9));
    expect(back.y, closeTo(p.y, 1e-9));
    // y up on the board means y down on the canvas.
    expect(m.toCanvas(const BoardPoint(0, 100)).dy, lessThan(m.center.dy));
  });

  testWidgets('dartboard golden', (tester) async {
    await tester.pumpWidget(
      Center(
        child: RepaintBoundary(
          child: SizedBox(
            width: _boardSize,
            height: _boardSize,
            child: CustomPaint(
              painter: DartboardPainter(
                highlighted: {const TripleField(20), DartField.outerBull},
                markers: [board.centerOf(const DoubleField(16))],
              ),
            ),
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(RepaintBoundary).first,
      matchesGoldenFile('goldens/dartboard.png'),
    );
  });
}
