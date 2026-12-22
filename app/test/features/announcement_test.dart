import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dartvision_app/features/game/announcement.dart';
import 'package:dartvision_app/l10n/app_localizations_de.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l10n = AppLocalizationsDe();

  X01Match play(X01Match match, String darts) {
    var m = match;
    for (final d in darts.split(' ')) {
      m = m.throwDart(DartThrown(DartField.parse(d)));
    }
    return m;
  }

  X01Match start(int score, {int legs = 1}) => X01Match(
    X01Settings(players: const ['Anna'], startScore: score, legsToWinSet: legs),
  );

  test('the score of a turn, a bust, a leg and the match', () {
    final match = start(301, legs: 2);
    final two = play(match, 'T20 T20');
    expect(announcementFor(match, two, l10n), isNull);
    final three = play(two, 'T20');
    expect(announcementFor(two, three, l10n), '180. Rest 121.');
    // Undo and corrections are silent.
    expect(announcementFor(three, two, l10n), isNull);
    expect(
      announcementFor(three, three.correct(0, DartField.parse('S20')), l10n),
      isNull,
    );

    final nearly = play(three, 'T20 S20');
    final bust = play(nearly, 'T20');
    expect(announcementFor(nearly, bust, l10n), 'Überworfen. Rest 121.');

    final before = play(bust, 'T20 T11');
    final leg = play(before, 'D14');
    expect(announcementFor(before, leg, l10n), 'Leg für Anna!');
    final last = play(leg, 'T20 T20 T20 T20 T11');
    expect(
      announcementFor(last, play(last, 'D14'), l10n),
      'Spiel gewonnen, Anna!',
    );
  });

  test('ending a turn early is announced as well', () {
    final one = play(start(301), 'S5');
    expect(announcementFor(one, one.endTurn(), l10n), '5. Rest 296.');
  });
}
