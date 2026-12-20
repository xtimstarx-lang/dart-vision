import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../game/format.dart';

/// Table with one column per player and one row per statistic.
class StatsTable extends StatelessWidget {
  /// Creates the table.
  const StatsTable({
    super.key,
    required this.names,
    required this.stats,
    this.matches,
  });

  /// Player names (column headers).
  final List<String> names;

  /// Statistics, same order as [names].
  final List<PlayerStats> stats;

  /// Matches played per player, shown as an extra row when given.
  final List<int>? matches;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rows = <(String, String Function(PlayerStats))>[
      (l10n.statsAverage, (s) => formatAverage(s.average)),
      (l10n.statsFirst9, (s) => formatAverage(s.first9Average)),
      (l10n.statsCheckoutRate, (s) => formatPercent(s.checkoutRate)),
      (
        l10n.statsHighestCheckout,
        (s) => s.highestCheckout == 0 ? '–' : '${s.highestCheckout}',
      ),
      (l10n.stats180, (s) => '${s.scores180}'),
      (l10n.stats140, (s) => '${s.scores140}'),
      (l10n.stats100, (s) => '${s.scores100}'),
      (l10n.statsLegsWon, (s) => '${s.legsWon}'),
      (l10n.statsDartsPerLeg, (s) => formatAverage(s.dartsPerLegWon)),
      (l10n.statsDarts, (s) => '${s.darts}'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 20,
        columns: [
          const DataColumn(label: Text('')),
          for (final n in names) DataColumn(label: Text(n), numeric: true),
        ],
        rows: [
          if (matches != null)
            DataRow(
              cells: [
                DataCell(Text(l10n.statsMatches)),
                for (final m in matches!) DataCell(Text('$m')),
              ],
            ),
          for (final (label, value) in rows)
            DataRow(
              cells: [
                DataCell(Text(label)),
                for (final s in stats) DataCell(Text(value(s))),
              ],
            ),
        ],
      ),
    );
  }
}
