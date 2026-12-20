import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../router.dart';
import '../stats/stats_table.dart';
import 'game_controller.dart';

/// Shown when a match is finished: winner and statistics.
class SummaryScreen extends ConsumerWidget {
  /// Creates the screen.
  const SummaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final stored = ref.watch(gameControllerProvider);
    if (stored == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l10n.gameNoMatch)),
      );
    }
    final match = stored.match;
    final winner = match.state.winner;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.summaryTitle),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Icon(
              Icons.emoji_events,
              size: 64,
              color: theme.colorScheme.primary,
            ),
            if (winner != null)
              Text(
                l10n.summaryWinner(match.settings.players[winner]),
                key: const Key('winner'),
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium,
              ),
            const SizedBox(height: 16),
            StatsTable(
              names: match.settings.players,
              stats: [
                for (var i = 0; i < match.settings.players.length; i++)
                  PlayerStats.of(match, i),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.replay),
              label: Text(l10n.summaryRematch),
              onPressed: () {
                ref.read(gameControllerProvider.notifier).rematch();
                context.pushReplacement(Routes.game);
              },
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.home),
              label: Text(l10n.summaryHome),
              onPressed: () => context.go(Routes.home),
            ),
          ],
        ),
      ),
    );
  }
}
