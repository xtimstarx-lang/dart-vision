import 'dart:async';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/calibration_store.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/screen_wake.dart';
import '../../router.dart';
import '../calibration/calibration_controller.dart';
import '../calibration/frame_painting.dart';
import '../game/format.dart';
import 'board_template_painter.dart';
import 'camera_session.dart';
import 'camera_view.dart';

/// Setup assistant (screen 3): live picture with the board template, hints
/// for placing the phone and a check that the picture is still. Offers the
/// last calibration (with its wire model over the live picture) and leads
/// to the calibration; once calibrated it shows the wire model live.
class CameraSetupScreen extends StatelessWidget {
  /// Creates the screen.
  const CameraSetupScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const UsesCamera(child: KeepScreenOn(child: _CameraSetupBody()));
}

class _CameraSetupBody extends ConsumerStatefulWidget {
  const _CameraSetupBody();

  @override
  ConsumerState<_CameraSetupBody> createState() => _CameraSetupBodyState();
}

class _CameraSetupBodyState extends ConsumerState<_CameraSetupBody> {
  bool _boardVisible = false;
  Timer? _refresh;

  /// The picture counts as still after this long without motion.
  static const _stillAfter = Duration(seconds: 2);

  @override
  void initState() {
    super.initState();
    // Stats change with every frame; refreshing a few times per second is
    // enough and keeps the UI cheap.
    _refresh = Timer.periodic(
      const Duration(milliseconds: 300),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final status = ref.watch(cameraSessionProvider).status;
    final session = ref.read(cameraSessionProvider.notifier);
    final stats = session.stats;
    final running = status == CameraStatus.running;
    final steady =
        running && stats.last != null && stats.stillFor >= _stillAfter;
    final active = ref.watch(calibrationProvider);
    final saved = ref.watch(savedCalibrationProvider).value;
    final frame = session.frameSize;
    final rotation = session.displayRotation;
    // The last calibration only fits if the camera delivers the same size.
    final offer =
        running &&
            active == null &&
            saved != null &&
            frame != null &&
            saved.matchesImage(frame.$1, frame.$2)
        ? saved
        : null;
    final shown = active ?? offer;

    final Widget overlay;
    if (running && shown != null && rotation != null) {
      overlay = CustomPaint(
        key: const Key('wireOverlay'),
        painter: WireModelPainter(
          wires: WireModel.of(shown),
          rotation: rotation,
          color: theme.colorScheme.secondary,
        ),
      );
    } else {
      overlay = CustomPaint(
        painter: BoardTemplatePainter(color: theme.colorScheme.primary),
      );
    }

    Widget hint(IconData icon, String text) =>
        ListTile(dense: true, leading: Icon(icon), title: Text(text));

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.cameraSetupTitle),
        actions: [
          IconButton(
            key: const Key('openDebug'),
            tooltip: l10n.setupDebug,
            icon: const Icon(Icons.speed),
            onPressed: () => context.push(Routes.visionDebug),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Center(child: CameraView(overlay: overlay)),
            if (running && active != null)
              Card(
                key: const Key('calibratedCard'),
                child: ListTile(
                  leading: Icon(
                    Icons.check_circle,
                    color: theme.colorScheme.primary,
                  ),
                  title: Text(l10n.setupCalibrated),
                  subtitle: Text(
                    session.exposureLocked
                        ? l10n.setupExposureLocked
                        : l10n.setupExposureNotLocked,
                  ),
                ),
              ),
            if (offer != null)
              Card(
                key: const Key('lastCalibrationCard'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.setupLastCalibration(
                          formatDateTime(offer.createdAt),
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.tonal(
                        key: const Key('useLastCalibration'),
                        onPressed: () =>
                            ref.read(calibrationProvider.notifier).use(offer),
                        child: Text(l10n.setupUseCalibration),
                      ),
                    ],
                  ),
                ),
              ),
            if (running && shown == null) ...[
              const SizedBox(height: 8),
              Text(l10n.setupTemplateHint, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Center(
                child: Chip(
                  key: const Key('steadiness'),
                  avatar: Icon(
                    steady ? Icons.check_circle : Icons.motion_photos_on,
                    color: steady
                        ? theme.colorScheme.primary
                        : theme.colorScheme.error,
                  ),
                  label: Text(steady ? l10n.setupSteady : l10n.setupMoving),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(l10n.setupHintsTitle, style: theme.textTheme.titleMedium),
            hint(Icons.place, l10n.setupHintPlace),
            hint(Icons.screen_rotation_alt, l10n.setupHintAngle),
            hint(Icons.crop_free, l10n.setupHintBoard),
            hint(Icons.lock, l10n.setupHintFixed),
            hint(Icons.light_mode, l10n.setupHintLight),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('openGuide'),
                icon: const Icon(Icons.menu_book),
                label: Text(l10n.setupGuideButton),
                onPressed: () => context.push(Routes.setupGuide),
              ),
            ),
            CheckboxListTile(
              key: const Key('boardVisible'),
              value: _boardVisible,
              onChanged: running
                  ? (v) => setState(() => _boardVisible = v ?? false)
                  : null,
              title: Text(l10n.setupBoardVisible),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('toCalibration'),
              icon: Icon(active == null ? Icons.arrow_forward : Icons.refresh),
              label: Text(
                active == null ? l10n.setupContinue : l10n.setupRecalibrate,
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: running && (_boardVisible || active != null)
                  ? () => context.push(Routes.calibration)
                  : null,
            ),
            if (active != null) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                key: const Key('toRecording'),
                icon: const Icon(Icons.fiber_manual_record),
                label: Text(l10n.setupRecord),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: running
                    ? () => context.push(Routes.recording)
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
