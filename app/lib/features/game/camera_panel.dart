import 'dart:async';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/calibration_store.dart';
import '../../data/settings_store.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/speech_service.dart';
import '../../router.dart';
import '../calibration/calibration_controller.dart';
import '../camera/camera_session.dart';
import '../camera/camera_view.dart';
import 'detection_painter.dart';
import 'game_controller.dart';
import 'game_detection.dart';

/// Camera input of the match: a small live picture with the detected tips
/// and, in words, what the detection is doing and what it needs.
class CameraPanel extends StatelessWidget {
  /// Creates the panel.
  const CameraPanel({super.key});

  @override
  Widget build(BuildContext context) => const UsesCamera(child: _PanelBody());
}

class _PanelBody extends ConsumerWidget {
  const _PanelBody();

  static const _previewHeight = 210.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final camera = ref.watch(cameraSessionProvider);
    final calibration = ref.watch(calibrationProvider);
    final detection = ref.watch(gameDetectionProvider);
    final settings = ref.watch(settingsProvider);

    ref.listen(gameDetectionProvider, (before, next) {
      if (!settings.speech) return;
      final speech = ref.read(speechServiceProvider);
      if (next.cameraMoved && !(before?.cameraMoved ?? false)) {
        unawaited(speech.speak(l10n.gameCameraMoved));
      }
      if (next.notice == DetectionNotice.dartsLeft &&
          before?.notice != DetectionNotice.dartsLeft) {
        unawaited(speech.speak(l10n.detectionPull));
      }
    });

    // Permission, errors, starting: the camera view explains itself.
    if (camera.status != CameraStatus.running) {
      return const Card(
        key: Key('cameraPanel'),
        child: SizedBox(width: double.infinity, child: CameraView()),
      );
    }

    final rotation = ref.read(cameraSessionProvider.notifier).displayRotation;
    final preview = SizedBox(
      height: _previewHeight,
      child: FittedBox(
        child: SizedBox(
          height: 640,
          child: CameraView(
            overlay: calibration == null || rotation == null
                ? null
                : CustomPaint(
                    key: const Key('gameOverlay'),
                    painter: DetectionPainter(
                      wires: WireModel.of(calibration),
                      rotation: rotation,
                      darts: detection.darts,
                      wireColor: theme.colorScheme.secondary,
                      minConfidence: settings.vision.minConfidence,
                    ),
                  ),
          ),
        ),
      ),
    );

    return Card(
      key: const Key('cameraPanel'),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            preview,
            const SizedBox(width: 12),
            Expanded(
              child: calibration == null
                  ? const _Uncalibrated()
                  : detection.active
                  ? _Running(detection: detection)
                  : const _NotStarted(),
            ),
          ],
        ),
      ),
    );
  }
}

/// The board has to be calibrated first.
class _Uncalibrated extends ConsumerWidget {
  const _Uncalibrated();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final saved = ref.watch(savedCalibrationProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          saved == null
              ? l10n.gameNotCalibrated
              : l10n.gameNotCalibratedButSaved,
        ),
        const SizedBox(height: 8),
        FilledButton.tonal(
          key: const Key('gameToCameraSetup'),
          onPressed: () => context.push(Routes.cameraSetup),
          child: Text(l10n.homeCamera, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

/// Waiting for the player to confirm the empty board.
class _NotStarted extends ConsumerWidget {
  const _NotStarted();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.gameEmptyQuestion),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('boardEmpty'),
          onPressed: ref.read(gameDetectionProvider.notifier).start,
          child: Text(l10n.gameBoardEmpty, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

class _Running extends ConsumerWidget {
  const _Running({required this.detection});

  final GameDetectionState detection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final darts = ref.watch(
      gameControllerProvider.select(
        (m) => m?.match.state.currentTurn?.darts.length ?? 0,
      ),
    );
    final (icon, status) = switch (detection.phase) {
      TurnPhase.learning => (Icons.hourglass_top, l10n.detectionLearning),
      TurnPhase.waiting => (Icons.adjust, l10n.detectionWaiting(darts + 1)),
      TurnPhase.motion => (Icons.motion_photos_on, l10n.detectionMotion),
      TurnPhase.occluded => (Icons.front_hand, l10n.detectionOccluded),
      TurnPhase.turnComplete => (Icons.pan_tool_alt, l10n.detectionPull),
      TurnPhase.removing => (Icons.pan_tool_alt, l10n.detectionRemoving),
    };
    final notice = switch (detection.notice) {
      DetectionNotice.nothingFound => l10n.noticeNothingFound,
      DetectionNotice.unclear => l10n.noticeUnclear,
      DetectionNotice.dartLost => l10n.noticeDartLost,
      DetectionNotice.dartsLeft => l10n.noticeDartsLeft,
      DetectionNotice.turnEndedEarly => l10n.noticeEndedEarly,
      null => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  status,
                  key: const Key('detectionStatus'),
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
        ),
        if (detection.cameraMoved) ...[
          const SizedBox(height: 8),
          Text(
            l10n.gameCameraMoved,
            key: const Key('cameraMoved'),
            style: TextStyle(color: scheme.error),
          ),
          Wrap(
            children: [
              TextButton(
                key: const Key('recalibrate'),
                onPressed: () => context.push(Routes.cameraSetup),
                child: Text(l10n.setupRecalibrate),
              ),
              TextButton(
                key: const Key('dismissMoved'),
                onPressed: ref
                    .read(gameDetectionProvider.notifier)
                    .dismissCameraMoved,
                child: Text(l10n.gameIgnore),
              ),
            ],
          ),
        ] else if (notice != null) ...[
          const SizedBox(height: 8),
          Text(notice, key: const Key('detectionNotice')),
        ],
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const Key('relearnBoard'),
            onPressed: ref.read(gameDetectionProvider.notifier).start,
            child: Text(l10n.gameRelearn),
          ),
        ),
      ],
    );
  }
}
