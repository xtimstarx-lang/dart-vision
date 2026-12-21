import 'dart:async';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/match_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/screen_wake.dart';
import '../../router.dart';
import '../../widgets/dartboard_input.dart';
import '../../widgets/field_grid_input.dart';
import '../../widgets/field_picker_sheet.dart';
import 'format.dart';
import 'game_controller.dart';

/// The match screen: scores, current turn, checkout hint and manual input.
class GameScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const GameScreen({super.key});

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen> {
  bool _gridInput = false;
  final Map<OutMode, CheckoutCalculator> _checkout = {};

  GameController get _controller => ref.read(gameControllerProvider.notifier);

  /// Records a dart with a short vibration as confirmation.
  void _throw(DartThrown dart) {
    unawaited(HapticFeedback.selectionClick());
    _controller.throwDart(dart);
  }

  Future<void> _correct(ThrownDart dart, int number) async {
    final l10n = AppLocalizations.of(context);
    final field = await showFieldPicker(
      context,
      title: l10n.gameCorrectTitle(number),
      current: dart.field,
    );
    if (field != null) _controller.correct(dart.eventIndex, field);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    ref.listen<StoredMatch?>(gameControllerProvider, (previous, next) {
      if (next == null) return;
      final before = previous?.match.state.legs.length ?? 0;
      final after = next.match.state;
      if (after.isFinished && !(previous?.match.isFinished ?? false)) {
        context.pushReplacement(Routes.summary);
      } else if (after.legs.length > before) {
        unawaited(HapticFeedback.mediumImpact());
        final name = after.players[after.legs.last.winner].name;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l10n.gameLegWon(name))));
      }
    });

    final stored = ref.watch(gameControllerProvider);
    if (stored == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l10n.gameNoMatch)),
      );
    }
    final match = stored.match;
    final s = match.state;
    final settings = match.settings;

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Scoreboard(match: match),
        const SizedBox(height: 8),
        _ActivePlayer(
          match: match,
          checkout: _checkout.putIfAbsent(
            settings.outMode,
            () => CheckoutCalculator(settings.outMode),
          ),
        ),
        const SizedBox(height: 8),
        _TurnSlots(turn: s.currentTurn, onTap: (dart, n) => _correct(dart, n)),
        if (s.turns.isNotEmpty) ...[
          const SizedBox(height: 4),
          _LastTurn(match: match, onTap: (dart, n) => _correct(dart, n)),
        ],
      ],
    );

    final input = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: false,
              icon: const Icon(Icons.adjust),
              label: Text(l10n.gameInputBoard),
            ),
            ButtonSegment(
              value: true,
              icon: const Icon(Icons.dialpad),
              label: Text(l10n.gameInputGrid, key: const Key('inputGrid')),
            ),
          ],
          selected: {_gridInput},
          onSelectionChanged: (v) => setState(() => _gridInput = v.first),
        ),
        const SizedBox(height: 8),
        if (_gridInput)
          FieldGridInput(onField: (f) => _throw(DartThrown(f)))
        else
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.42,
            ),
            child: DartboardInput(
              markers: [
                for (final d in s.currentTurn?.darts ?? const <ThrownDart>[])
                  if (d.point != null) d.point!,
              ],
              onHit: (hit) => _throw(DartThrown(hit.field, point: hit.point)),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('undo'),
                icon: const Icon(Icons.undo),
                label: Text(l10n.gameUndo),
                onPressed: match.canUndo ? _controller.undo : null,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                key: const Key('miss'),
                onPressed: () => _throw(const DartThrown(DartField.miss)),
                child: Text(l10n.gameMiss),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonal(
                key: const Key('endTurn'),
                onPressed: _controller.endTurn,
                child: Text(l10n.gameEndTurn, textAlign: TextAlign.center),
              ),
            ),
          ],
        ),
      ],
    );

    final title = settings.usesSets
        ? l10n.gameSetLegInfo(s.setNumber, s.legNumber)
        : l10n.gameLegInfo(s.legNumber);

    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text('${settings.startScore} · $title'),
        actions: [
          IconButton(
            tooltip: l10n.gameUndo,
            icon: const Icon(Icons.undo),
            onPressed: match.canUndo ? _controller.undo : null,
          ),
        ],
      ),
      body: SafeArea(
        child: OrientationBuilder(
          builder: (context, orientation) => orientation == Orientation.portrait
              ? ListView(
                  padding: const EdgeInsets.all(12),
                  children: [info, const SizedBox(height: 12), input],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(12),
                        children: [info],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(12),
                        children: [input],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
    return KeepScreenOn(child: scaffold);
  }
}

class _Scoreboard extends StatelessWidget {
  const _Scoreboard({required this.match});

  final X01Match match;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = match.state;
    final usesSets = match.settings.usesSets;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < s.players.length; i++)
            Card(
              color: i == s.currentPlayer
                  ? theme.colorScheme.primaryContainer
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.players[i].name, style: theme.textTheme.titleSmall),
                    Text(
                      '${i == s.currentPlayer ? s.currentRemaining : s.players[i].remaining}',
                      key: Key('remaining$i'),
                      style: theme.textTheme.headlineSmall,
                    ),
                    Text(
                      usesSets
                          ? l10n.gameSetsLegs(
                              s.players[i].setsWon,
                              s.players[i].legsWonInSet,
                            )
                          : l10n.gameLegs(s.players[i].legsWonInSet),
                      style: theme.textTheme.bodySmall,
                    ),
                    Text(
                      l10n.gameAverage(
                        formatAverage(PlayerStats.of(match, i).average),
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActivePlayer extends StatelessWidget {
  const _ActivePlayer({required this.match, required this.checkout});

  final X01Match match;
  final CheckoutCalculator checkout;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = match.state;
    final player = s.players[s.currentPlayer];
    final rest = s.currentRemaining;
    final turn = s.currentTurn;
    final isIn =
        player.isIn || (turn?.countedDarts.any((d) => d.scored > 0) ?? false);

    String hint;
    if (!isIn) {
      hint = l10n.gameNotIn;
    } else {
      final route = checkout.suggest(rest, dartsLeft: s.dartsLeftInTurn);
      if (route != null) {
        hint = l10n.gameCheckout(route.map((f) => f.label).join(' '));
      } else if (rest <= 170) {
        hint = l10n.gameNoCheckout;
      } else {
        hint = '';
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        child: Column(
          children: [
            Text(player.name, style: theme.textTheme.titleLarge),
            FittedBox(
              child: Text(
                '$rest',
                key: const Key('activeRemaining'),
                style: theme.textTheme.displayLarge?.copyWith(
                  fontSize: 96,
                  fontWeight: FontWeight.bold,
                  height: 1.1,
                ),
              ),
            ),
            if (hint.isNotEmpty)
              Text(
                hint,
                key: const Key('checkoutHint'),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

typedef _DartTap = void Function(ThrownDart dart, int number);

class _TurnSlots extends StatelessWidget {
  const _TurnSlots({required this.turn, required this.onTap});

  final Turn? turn;
  final _DartTap onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final darts = turn?.darts ?? const <ThrownDart>[];
    return Row(
      children: [
        for (var i = 0; i < 3; i++)
          Expanded(
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: Key('slot$i'),
                onTap: i < darts.length ? () => onTap(darts[i], i + 1) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    children: [
                      Text(
                        l10n.gameDartSlot(i + 1),
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        i < darts.length ? darts[i].field.label : '–',
                        style: theme.textTheme.titleLarge?.copyWith(
                          decoration: i < darts.length && darts[i].isVoid
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LastTurn extends StatelessWidget {
  const _LastTurn({required this.match, required this.onTap});

  final X01Match match;
  final _DartTap onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final turn = match.state.turns.last;
    final name = match.settings.players[turn.playerIndex];
    final points = turn.bust ? l10n.gameBust : '${turn.scored}';
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        Text(l10n.gameLastTurn(name, points), key: const Key('lastTurn')),
        for (var i = 0; i < turn.darts.length; i++)
          ActionChip(
            label: Text(turn.darts[i].field.label),
            onPressed: () => onTap(turn.darts[i], i + 1),
          ),
      ],
    );
  }
}
