import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/match_repository.dart';
import '../../l10n/app_localizations.dart';
import '../game/format.dart';
import 'stats_table.dart';

/// Statistics over all stored matches, grouped by player name.
class StatsScreen extends ConsumerWidget {
  /// Creates the screen.
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final matches = ref.watch(storedMatchesProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.statsTitle)),
      body: SafeArea(
        child: matches.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (list) {
            final byName = <String, PlayerStats>{};
            final played = <String, int>{};
            for (final stored in list) {
              final m = stored.match;
              for (var i = 0; i < m.settings.players.length; i++) {
                final name = m.settings.players[i];
                byName[name] =
                    (byName[name] ?? const PlayerStats()) +
                    PlayerStats.of(m, i);
                played[name] = (played[name] ?? 0) + 1;
              }
            }
            if (byName.isEmpty) {
              return Center(child: Text(l10n.statsEmpty));
            }
            final names = byName.keys.toList()..sort();
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                StatsTable(
                  names: names,
                  stats: [for (final n in names) byName[n]!],
                  matches: [for (final n in names) played[n]!],
                ),
                const SizedBox(height: 24),
                Text(
                  l10n.statsHistory,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final stored in list) _HistoryTile(stored: stored),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One past match: players, averages, date and result.
class _HistoryTile extends ConsumerWidget {
  const _HistoryTile({required this.stored});

  final StoredMatch stored;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.statsDeleteMatch),
        content: Text(l10n.statsDeleteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const Key('confirmDelete'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(matchRepositoryProvider).delete(stored.id);
    ref.invalidate(storedMatchesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final m = stored.match;
    final players = m.settings.players;
    final averages = [
      for (var i = 0; i < players.length; i++)
        '${players[i]} ${formatAverage(PlayerStats.of(m, i).average)}',
    ].join(' · ');
    final winner = m.state.winner;
    final result = winner == null
        ? l10n.statsMatchOpen
        : l10n.statsMatchWinner(players[winner]);
    return ListTile(
      key: Key('history_${stored.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text('${m.settings.startScore} · $averages'),
      subtitle: Text('${formatDateTime(stored.createdAt)} · $result'),
      trailing: IconButton(
        tooltip: l10n.statsDeleteMatch,
        icon: const Icon(Icons.delete_outline),
        onPressed: () => _delete(context, ref),
      ),
    );
  }
}
