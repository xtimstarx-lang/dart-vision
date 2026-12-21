import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/recording_store.dart';
import '../../l10n/app_localizations.dart';
import '../../router.dart';
import '../game/format.dart';

/// All recording sessions, newest first, with the way to a new one and to
/// the evaluation.
class SessionsScreen extends ConsumerWidget {
  /// Creates the screen.
  const SessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sessions = ref.watch(recordingSessionsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.sessionsTitle),
        actions: [
          IconButton(
            key: const Key('sessionsEvaluation'),
            tooltip: l10n.sessionsEvaluation,
            icon: const Icon(Icons.analytics),
            onPressed: () => context.push(Routes.evaluation),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('sessionsNew'),
        icon: const Icon(Icons.add_a_photo),
        label: Text(l10n.sessionsNew),
        onPressed: () => context.push(Routes.recording),
      ),
      body: switch (sessions) {
        AsyncData(:final value) when value.isEmpty => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              l10n.sessionsEmpty,
              key: const Key('sessionsEmpty'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        AsyncData(:final value) => ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          children: [
            for (final s in value)
              Card(
                child: ListTile(
                  key: Key('session_${s.meta.sessionId}'),
                  leading: const Icon(Icons.photo_library),
                  title: Text(formatDateTime(s.meta.createdAt.toLocal())),
                  subtitle: Text(
                    l10n.sessionSubtitle(s.captures.length, s.labeledCount),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(Routes.session(s.meta.sessionId)),
                ),
              ),
          ],
        ),
        AsyncError(:final error) => Center(child: Text('$error')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}
