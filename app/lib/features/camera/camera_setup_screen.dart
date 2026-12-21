import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../platform/screen_wake.dart';
import '../../router.dart';
import 'board_template_painter.dart';
import 'camera_session.dart';
import 'camera_view.dart';

/// Setup assistant (screen 3): live picture with the board template, hints
/// for placing the phone and a check that the picture is still.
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
    final stats = ref.read(cameraSessionProvider.notifier).stats;
    final running = status == CameraStatus.running;
    final steady =
        running && stats.last != null && stats.stillFor >= _stillAfter;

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
            Center(
              child: CameraView(
                overlay: CustomPaint(
                  painter: BoardTemplatePainter(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ),
            if (running) ...[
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
              icon: const Icon(Icons.arrow_forward),
              label: Text(l10n.setupContinue),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: running && _boardVisible
                  ? () => ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.setupCalibrationLater)),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
