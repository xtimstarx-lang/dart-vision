import 'dart:convert';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/match_repository.dart';
import '../../data/recording_store.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/share_service.dart';
import '../game/format.dart';

/// What the evaluation is computed from.
class EvaluationData {
  /// Collects the darts with a prediction from [sessions] (labelled
  /// captures) and [matches] (detected darts, possibly corrected).
  EvaluationData(List<RecordingSession> sessions, List<StoredMatch> matches)
    : captures = sessions.fold(0, (n, s) => n + s.captures.length),
      labeled = sessions.fold(0, (n, s) => n + s.labeledCount),
      samples = [
        for (final s in sessions) ...samplesFromSession(s),
        for (final m in matches)
          ...samplesFromEvents(m.match.events, source: m.id),
      ];

  /// Captures over all sessions.
  final int captures;

  /// Labelled captures over all sessions.
  final int labeled;

  /// Darts with prediction and truth.
  final List<EvaluationSample> samples;

  /// The figures.
  late final EvaluationReport report = EvaluationReport.of(samples);
}

/// The evaluation data; recomputed when sessions or matches change.
final evaluationProvider = FutureProvider<EvaluationData>((ref) async {
  final sessions = await ref.watch(recordingSessionsProvider.future);
  final matches = await ref.watch(storedMatchesProvider.future);
  return EvaluationData(sessions, matches);
});

/// Evaluation screen (spec M5): field, segment and ring accuracy, the most
/// frequent confusions, mean error in mm and latency, with CSV export.
class EvaluationScreen extends ConsumerWidget {
  /// Creates the screen.
  const EvaluationScreen({super.key});

  Future<void> _share(WidgetRef ref, EvaluationData data) async {
    final store = ref.read(recordingStoreProvider);
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${now.year}-${two(now.month)}-${two(now.day)}'
        '_${two(now.hour)}${two(now.minute)}${two(now.second)}';
    final summary = await store.writeShareFile(
      'dartvision_auswertung_$stamp.csv',
      utf8.encode(data.report.summaryCsv()),
    );
    final darts = await store.writeShareFile(
      'dartvision_darts_$stamp.csv',
      utf8.encode(EvaluationReport.samplesCsv(data.samples)),
    );
    await ref.read(shareServiceProvider).shareFiles([summary, darts]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final loaded = ref.watch(evaluationProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.evaluationTitle)),
      body: switch (loaded) {
        AsyncData(:final value) => _content(context, ref, value),
        AsyncError(:final error) => Center(child: Text('$error')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _content(BuildContext context, WidgetRef ref, EvaluationData data) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final r = data.report;
    Widget row(String key, String label, String value) => Padding(
      key: Key(key),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
    String ms(double v) => v.toStringAsFixed(0);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          l10n.evaluationLabeled(data.labeled, data.captures),
          key: const Key('evaluationLabeled'),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        if (data.samples.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                l10n.evaluationNoPredictions,
                key: const Key('evaluationEmpty'),
              ),
            ),
          )
        else ...[
          Text(
            l10n.evaluationDarts(r.count),
            key: const Key('evaluationDarts'),
          ),
          row(
            'evaluationField',
            l10n.evaluationField,
            formatPercent(r.fieldAccuracy),
          ),
          row(
            'evaluationSegment',
            l10n.evaluationSegment,
            formatPercent(r.segmentAccuracy),
          ),
          row(
            'evaluationRing',
            l10n.evaluationRing,
            formatPercent(r.ringAccuracy),
          ),
          if (r.meanErrorMm case final mm?)
            row(
              'evaluationError',
              l10n.evaluationError,
              l10n.evaluationErrorValue(formatAverage(mm), r.errorSamples),
            ),
          if ((r.meanLatencyMs, r.p95LatencyMs) case (final mean?, final p95?))
            row(
              'evaluationLatency',
              l10n.evaluationLatency,
              l10n.evaluationLatencyValue(ms(mean), '$p95'),
            ),
          if (r.confusions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(l10n.evaluationConfusions, style: theme.textTheme.titleMedium),
            for (final c in r.confusions.take(10))
              ListTile(
                dense: true,
                title: Text(
                  l10n.evaluationConfusion(
                    c.predicted.label,
                    c.actual.label,
                    c.count,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('evaluationShare'),
            icon: const Icon(Icons.ios_share),
            label: Text(l10n.evaluationShareCsv),
            onPressed: () => _share(ref, data),
          ),
        ],
      ],
    );
  }
}
