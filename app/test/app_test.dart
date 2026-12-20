import 'package:dartvision_app/app.dart';
import 'package:dartvision_app/widgets/dartboard_input.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('start screen opens the board test and scores a tap', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: DartVisionApp()));
    await tester.pumpAndSettle();

    expect(find.text('DartVision'), findsOneWidget);
    await tester.tap(find.text('Dartscheibe testen'));
    await tester.pumpAndSettle();

    expect(find.text('Tippe auf ein Feld der Scheibe.'), findsOneWidget);

    // The exact centre of the board is the bull.
    await tester.tapAt(tester.getCenter(find.byType(DartboardInput)));
    await tester.pump();
    expect(find.text('Bull · 50 Punkte'), findsOneWidget);
  });
}
