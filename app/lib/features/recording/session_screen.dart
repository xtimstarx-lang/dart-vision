import 'dart:async';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/recording_store.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/share_service.dart';
import '../../router.dart';
import '../game/format.dart';
import 'label_draft.dart';

/// One recording session: its captures with their labels, labelling,
/// export as ZIP and deletion.
class SessionScreen extends ConsumerStatefulWidget {
  /// Creates the screen for session [id].
  const SessionScreen({super.key, required this.id});

  /// Session id.
  final String id;

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  bool _exporting = false;

  /// After the warning, writes the ZIP and opens the share dialog.
  Future<void> _export(RecordingSession session) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('exportWarning'),
        icon: const Icon(Icons.privacy_tip),
        title: Text(l10n.exportWarningTitle),
        content: Text(l10n.exportWarningText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const Key('exportConfirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.exportConfirm),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await ref
          .read(recordingStoreProvider)
          .exportZip(session, exportFileName(DateTime.now()));
      appLog.info('recording', 'Export ${session.meta.sessionId} erstellt');
      await ref.read(shareServiceProvider).shareFiles([
        path,
      ], subject: l10n.exportSubject(session.meta.sessionId));
    } on Object catch (e) {
      appLog.error('recording', 'Export fehlgeschlagen', e);
      messenger.showSnackBar(SnackBar(content: Text(l10n.exportFailed('$e'))));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _delete(RecordingSession session) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.sessionDeleteTitle),
        content: Text(l10n.sessionDeleteText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const Key('sessionDeleteConfirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(recordingStoreProvider).delete(session.meta.sessionId);
    appLog.info('recording', 'Sitzung ${session.meta.sessionId} gelöscht');
    ref.invalidate(recordingSessionsProvider);
    if (mounted) context.pop();
  }

  /// The first capture without a label, otherwise the first one.
  static Capture? _toLabel(RecordingSession s) =>
      s.captures.where((c) => c.label == null).firstOrNull ??
      s.captures.firstOrNull;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final loaded = ref.watch(recordingSessionProvider(widget.id));
    final session = loaded.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          session == null
              ? l10n.sessionsTitle
              : formatDateTime(session.meta.createdAt.toLocal()),
        ),
        actions: [
          if (session != null) ...[
            IconButton(
              key: const Key('sessionExport'),
              tooltip: l10n.sessionExport,
              icon: _exporting
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.ios_share),
              onPressed: _exporting || session.captures.isEmpty
                  ? null
                  : () => _export(session),
            ),
            IconButton(
              key: const Key('sessionDelete'),
              tooltip: l10n.sessionDelete,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(session),
            ),
          ],
        ],
      ),
      body: switch (loaded) {
        AsyncData(value: final s?) => ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Text(
              l10n.sessionSubtitle(s.captures.length, s.labeledCount),
              key: const Key('sessionSummary'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (s.captures.isEmpty)
              Text(l10n.sessionEmpty)
            else
              FilledButton.icon(
                key: const Key('sessionLabel'),
                icon: const Icon(Icons.edit_location_alt),
                label: Text(l10n.sessionLabel),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () => context.push(
                  Routes.label(s.meta.sessionId, _toLabel(s)!.id),
                ),
              ),
            const SizedBox(height: 8),
            for (final c in s.captures.reversed)
              ListTile(
                key: Key('capture_${c.id}'),
                leading: Icon(
                  c.label == null ? Icons.radio_button_unchecked : Icons.check,
                ),
                title: Text(l10n.captureTitle(c.id)),
                subtitle: Text(
                  [
                    labelSummary(
                          c.label,
                          removal: l10n.captureRemoval,
                          nothing: l10n.captureNothing,
                        ) ??
                        l10n.captureOpen,
                    if (c.trigger == CaptureTrigger.manual) l10n.captureManual,
                    if (c.longMotion) l10n.captureLong,
                  ].join(' · '),
                ),
                onTap: () => context.push(Routes.label(s.meta.sessionId, c.id)),
              ),
          ],
        ),
        AsyncData() => Center(child: Text(l10n.sessionNotFound)),
        AsyncError(:final error) => Center(child: Text('$error')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}
