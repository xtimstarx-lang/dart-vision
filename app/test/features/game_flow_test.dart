import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers.dart';

/// Opens the setup, optionally changes start score, names and legs, and
/// starts the match with the key grid as input.
Future<void> startMatch(
  WidgetTester tester, {
  String? startScore,
  List<String> names = const [],
  int legs = 1,
}) async {
  await tapKey(tester, 'homeNewGame');
  if (startScore != null) {
    await tester.tap(find.text(startScore));
    await tester.pumpAndSettle();
  }
  for (var i = 0; i < names.length; i++) {
    await tester.enterText(find.byKey(Key('playerName$i')), names[i]);
  }
  for (var l = 3; l > legs; l--) {
    await tapKey(tester, 'legsMinus');
  }
  await showKey(tester, 'legsValue');
  expect(textOf(tester, 'legsValue'), '$legs');
  await tapKey(tester, 'startGame');
  await tapKey(tester, 'inputGrid');
}

void main() {
  testWidgets('a complete 501 leg can be played with the key grid', (
    tester,
  ) async {
    usePhoneSize(tester);
    final repo = MemoryMatchRepository();
    await tester.pumpWidget(testApp(repo));
    await tester.pumpAndSettle();

    await startMatch(tester, names: ['Anna', 'Ben']);
    expect(textOf(tester, 'activeRemaining'), '501');

    await throwOnGrid(tester, 'T20 T20 T20');
    expect(textOf(tester, 'remaining0'), '321');
    expect(textOf(tester, 'lastTurn'), 'Letzte Aufnahme Anna: 180');
    // Three darts end the turn on their own: Ben is up.
    expect(textOf(tester, 'activeRemaining'), '501');

    await throwOnGrid(tester, 'S1 S1 S1');
    expect(textOf(tester, 'remaining1'), '498');

    await throwOnGrid(tester, 'T20 T20 T20');
    expect(textOf(tester, 'remaining0'), '141');

    // Ben throws one dart and ends the turn early.
    await throwOnGrid(tester, 'S5');
    expect(textOf(tester, 'activeRemaining'), '493');
    await tapKey(tester, 'endTurn');
    expect(textOf(tester, 'remaining1'), '493');

    expect(textOf(tester, 'activeRemaining'), '141');
    expect(textOf(tester, 'checkoutHint'), 'Checkout: T20 T19 D12');
    await throwOnGrid(tester, 'T20 T19');
    expect(textOf(tester, 'checkoutHint'), 'Checkout: D12');
    await throwOnGrid(tester, 'D12');

    // The match is over: summary with winner and statistics.
    expect(find.text('Spiel beendet'), findsOneWidget);
    expect(textOf(tester, 'winner'), 'Anna gewinnt!');
    expect(repo.files, hasLength(1));
    expect(repo.files.values.single['finished'], isTrue);

    // Back home, the statistics list both players.
    await tapText(tester, 'Zum Start');
    expect(find.byKey(const Key('homeResume')), findsNothing);
    await tapKey(tester, 'homeStats');
    expect(find.text('Anna'), findsOneWidget);
    expect(find.text('Ben'), findsOneWidget);
  });

  testWidgets('bust, undo and correcting a dart', (tester) async {
    usePhoneSize(tester);
    await tester.pumpWidget(testApp(MemoryMatchRepository()));
    await tester.pumpAndSettle();

    await startMatch(tester, startScore: '301');
    await throwOnGrid(tester, 'T20 T20 T20');
    await throwOnGrid(tester, 'Miss Miss Miss');
    await throwOnGrid(tester, 'T20 S20 S20');
    expect(textOf(tester, 'remaining0'), '21');
    await tapKey(tester, 'miss');
    await tapKey(tester, 'miss');
    await tapKey(tester, 'miss');

    // 20 leaves 1, which cannot be finished on a double: bust.
    await throwOnGrid(tester, 'S20');
    expect(textOf(tester, 'lastTurn'), 'Letzte Aufnahme Spieler 1: Überworfen');
    expect(textOf(tester, 'remaining0'), '21');
    expect(textOf(tester, 'activeRemaining'), '301');

    // Undo brings Spieler 1 back to 21 with a fresh turn.
    await tapKey(tester, 'undo');
    expect(textOf(tester, 'activeRemaining'), '21');

    // A wrong entry is fixed by tapping its slot.
    await throwOnGrid(tester, 'S1');
    expect(textOf(tester, 'activeRemaining'), '20');
    await tapKey(tester, 'slot0');
    expect(find.text('Dart 1 korrigieren'), findsOneWidget);
    await throwOnGrid(tester, 'S5', within: find.byType(BottomSheet));
    expect(textOf(tester, 'activeRemaining'), '16');
    expect(textOf(tester, 'checkoutHint'), 'Checkout: D8');

    await throwOnGrid(tester, 'D8');
    expect(textOf(tester, 'winner'), 'Spieler 1 gewinnt!');
  });

  testWidgets('an unfinished match is offered again after a restart', (
    tester,
  ) async {
    usePhoneSize(tester);
    final repo = MemoryMatchRepository();
    await tester.pumpWidget(testApp(repo));
    await tester.pumpAndSettle();
    await startMatch(tester, names: ['Anna', 'Ben'], legs: 3);
    await throwOnGrid(tester, 'T20');
    expect(textOf(tester, 'activeRemaining'), '441');

    // Restart: a fresh widget tree that only shares the stored files.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(testApp(repo));
    await tester.pumpAndSettle();

    expect(find.textContaining('Anna, Ben · 501'), findsOneWidget);
    await tapKey(tester, 'homeResume');
    expect(textOf(tester, 'activeRemaining'), '441');
    expect(find.text('T20'), findsOneWidget);
  });

  testWidgets('a free start score, and deleting a match from the history', (
    tester,
  ) async {
    usePhoneSize(tester);
    final repo = MemoryMatchRepository();
    await tester.pumpWidget(testApp(repo));
    await tester.pumpAndSettle();

    await tapKey(tester, 'homeNewGame');
    await tapKey(tester, 'customScoreOption');
    await tester.enterText(find.byKey(const Key('customScore')), '1');
    await tester.pump();
    expect(find.text('Bitte eine Zahl von 2 bis 1001 eingeben.'), findsOne);
    await tester.enterText(find.byKey(const Key('customScore')), '41');
    await tester.pump();
    expect(find.text('Bitte eine Zahl von 2 bis 1001 eingeben.'), findsNothing);
    await tester.enterText(find.byKey(const Key('playerName0')), 'Anna');
    await tapKey(tester, 'legsMinus');
    await tapKey(tester, 'legsMinus');
    await tapKey(tester, 'startGame');
    await tapKey(tester, 'inputGrid');

    expect(textOf(tester, 'activeRemaining'), '41');
    expect(textOf(tester, 'checkoutHint'), 'Checkout: S9 D16');
    await throwOnGrid(tester, 'S9 D16');
    expect(textOf(tester, 'winner'), 'Anna gewinnt!');

    await tapText(tester, 'Zum Start');
    await tapKey(tester, 'homeStats');
    expect(find.text('Verlauf'), findsOneWidget);
    expect(find.textContaining('Sieg: Anna'), findsOneWidget);

    await tester.tap(find.byTooltip('Spiel löschen'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'confirmDelete');
    expect(find.text('Noch keine Spiele gespeichert.'), findsOneWidget);
    expect(repo.files, isEmpty);
  });
}
