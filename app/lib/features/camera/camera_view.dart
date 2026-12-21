import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../platform/orientation_lock.dart';
import 'camera_session.dart';

/// Shows the live preview while the camera runs, otherwise the matching
/// explanation: why the app needs the camera, how to allow it in the
/// settings, or what went wrong.
class CameraView extends ConsumerWidget {
  /// Creates the view; [overlay] is painted over the preview.
  const CameraView({super.key, this.overlay});

  /// Optional overlay, e.g. the board template.
  final Widget? overlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(cameraSessionProvider);
    final session = ref.read(cameraSessionProvider.notifier);

    Widget message(
      IconData icon,
      String text, {
      String? button,
      Key? buttonKey,
      VoidCallback? onPressed,
    }) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: theme.colorScheme.primary),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
          if (button != null) ...[
            const SizedBox(height: 16),
            FilledButton(
              key: buttonKey,
              onPressed: onPressed,
              child: Text(button),
            ),
          ],
        ],
      ),
    );

    return switch (state.status) {
      CameraStatus.running => Stack(
        children: [
          state.handle!.buildPreview(),
          if (overlay != null) Positioned.fill(child: overlay!),
        ],
      ),
      CameraStatus.needsPermission => message(
        Icons.photo_camera,
        l10n.cameraPermissionText,
        button: l10n.cameraAllow,
        buttonKey: const Key('allowCamera'),
        onPressed: session.requestPermission,
      ),
      CameraStatus.permanentlyDenied => message(
        Icons.no_photography,
        l10n.cameraDeniedText,
        button: l10n.cameraOpenSettings,
        buttonKey: const Key('openSettings'),
        onPressed: session.openSettings,
      ),
      CameraStatus.restricted => message(
        Icons.no_photography,
        l10n.cameraRestrictedText,
      ),
      CameraStatus.error => message(
        Icons.error_outline,
        l10n.cameraErrorText('${state.error}'),
        button: l10n.cameraRetry,
        buttonKey: const Key('retryCamera'),
        onPressed: session.retry,
      ),
      CameraStatus.paused => message(Icons.pause_circle, l10n.cameraPaused),
      CameraStatus.idle ||
      CameraStatus.checking ||
      CameraStatus.starting => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(l10n.cameraChecking),
          ],
        ),
      ),
    };
  }
}

/// Starts the camera session while this widget is shown and stops it
/// afterwards, and holds the screen in portrait meanwhile. Screens that need
/// the camera wrap their content in it.
class UsesCamera extends ConsumerStatefulWidget {
  /// Wraps [child].
  const UsesCamera({super.key, required this.child});

  /// Screen content.
  final Widget child;

  @override
  ConsumerState<UsesCamera> createState() => _UsesCameraState();
}

class _UsesCameraState extends ConsumerState<UsesCamera> {
  late final CameraSession _session = ref.read(cameraSessionProvider.notifier);
  late final OrientationLock _orientation = ref.read(orientationLockProvider);

  @override
  void initState() {
    super.initState();
    _orientation.acquire();
    // After the first frame, so the session can update its state safely.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _session.start();
    });
  }

  @override
  void dispose() {
    _session.stop();
    _orientation.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
