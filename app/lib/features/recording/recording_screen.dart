import 'dart:async';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../platform/screen_wake.dart';
import '../../router.dart';
import '../calibration/calibration_controller.dart';
import '../calibration/frame_painting.dart';
import '../camera/camera_session.dart';
import '../camera/camera_view.dart';
import 'recording_controller.dart';

/// Recording mode (spec M5): live picture with the wire model; after every
/// throw the pictures before and after are stored for labelling.
class RecordingScreen extends StatelessWidget {
  /// Creates the screen.
  const RecordingScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const UsesCamera(child: KeepScreenOn(child: _RecordingBody()));
}

class _RecordingBody extends ConsumerStatefulWidget {
  const _RecordingBody();

  @override
  ConsumerState<_RecordingBody> createState() => _RecordingBodyState();
}

class _RecordingBodyState extends ConsumerState<_RecordingBody> {
  late final RecordingController _recording;
  bool _keepSequence = false;

  @override
  void initState() {
    super.initState();
    _recording = ref.read(recordingProvider.notifier);
  }

  @override
  void dispose() {
    // Leaving the screen ends the session; what was stored stays.
    unawaited(_recording.stop());
    super.dispose();
  }

  Future<void> _finish() async {
    final id = await _recording.stop();
    if (!mounted || id == null) return;
    context.pushReplacement(Routes.session(id));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final camera = ref.watch(cameraSessionProvider);
    final session = ref.read(cameraSessionProvider.notifier);
    final calibration = ref.watch(calibrationProvider);
    final state = ref.watch(recordingProvider);
    final running = camera.status == CameraStatus.running;
    final rotation = session.displayRotation;
    final active = state.status != RecordingStatus.idle;

    if (calibration == null && !active) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.recordingTitle)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.adjust, size: 48, color: theme.colorScheme.primary),
                const SizedBox(height: 12),
                Text(
                  l10n.recordingNeedsCalibration,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  key: const Key('recordingToSetup'),
                  onPressed: () => context.pushReplacement(Routes.cameraSetup),
                  child: Text(l10n.recordingToSetup),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final status = switch (state.status) {
      RecordingStatus.idle => null,
      RecordingStatus.starting => l10n.recordingStatusStarting,
      RecordingStatus.waiting => l10n.recordingStatusWaiting,
      RecordingStatus.moving => l10n.recordingStatusMoving,
      RecordingStatus.saving => l10n.recordingStatusSaving,
    };
    final last = state.last;
    final error = state.error;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.recordingTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Center(
              child: CameraView(
                overlay: running && calibration != null && rotation != null
                    ? CustomPaint(
                        painter: WireModelPainter(
                          wires: WireModel.of(calibration),
                          rotation: rotation,
                          color: theme.colorScheme.secondary,
                        ),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            if (status != null) ...[
              Center(
                child: Chip(
                  key: const Key('recordingStatus'),
                  avatar: Icon(switch (state.status) {
                    RecordingStatus.moving => Icons.motion_photos_on,
                    RecordingStatus.saving => Icons.save,
                    _ => Icons.fiber_manual_record,
                  }, color: theme.colorScheme.error),
                  label: Text(status),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.recordingCount(state.count),
                key: const Key('recordingCount'),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              if (last != null)
                Text(
                  l10n.recordingLast(last.id),
                  key: const Key('recordingLast'),
                  textAlign: TextAlign.center,
                ),
            ],
            if (error != null)
              Text(
                l10n.recordingError(error),
                key: const Key('recordingError'),
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            const SizedBox(height: 12),
            if (!active) ...[
              Text(l10n.recordingHint),
              SwitchListTile(
                key: const Key('recordingKeepSequence'),
                value: _keepSequence,
                onChanged: (v) => setState(() => _keepSequence = v),
                title: Text(l10n.recordingKeepSequence),
                subtitle: Text(l10n.recordingKeepSequenceHint),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('recordingStart'),
                icon: const Icon(Icons.fiber_manual_record),
                label: Text(l10n.recordingStart),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: running
                    ? () => _recording.start(keepSequence: _keepSequence)
                    : null,
              ),
            ] else ...[
              FilledButton.tonalIcon(
                key: const Key('recordingCaptureNow'),
                icon: const Icon(Icons.camera),
                label: Text(l10n.recordingCaptureNow),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: state.session != null && running
                    ? _recording.captureNow
                    : null,
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('recordingFinish'),
                icon: const Icon(Icons.stop),
                label: Text(l10n.recordingFinish),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: state.session != null ? _finish : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
