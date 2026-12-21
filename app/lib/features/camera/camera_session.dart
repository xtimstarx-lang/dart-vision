import 'dart:async';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../platform/camera_service.dart';
import '../../platform/frame_processor.dart';
import '../../platform/plugin_camera_service.dart';
import '../../platform/vision_worker.dart';
import 'vision_stats.dart';

/// Where the camera stands.
enum CameraStatus {
  /// Not in use.
  idle,

  /// Asking the system whether the camera is allowed.
  checking,

  /// Not allowed yet; the app explains why it needs the camera and asks.
  needsPermission,

  /// Refused for good; only the system settings can change it.
  permanentlyDenied,

  /// Blocked by the system (e.g. parental controls).
  restricted,

  /// Opening the camera.
  starting,

  /// Preview and frames are running.
  running,

  /// Released because the app went to the background.
  paused,

  /// Opening failed.
  error,
}

/// State of the camera session.
class CameraSessionState {
  /// Creates a state.
  const CameraSessionState(this.status, {this.handle, this.error});

  /// Current status.
  final CameraStatus status;

  /// The open camera while [status] is [CameraStatus.running].
  final CameraHandle? handle;

  /// What went wrong, for [CameraStatus.error].
  final Object? error;
}

/// Camera access; replaced by a fake in tests.
final cameraServiceProvider = Provider<CameraService>(
  (ref) => PluginCameraService(),
);

/// Creates the frame processor; the app uses the background isolate.
final frameProcessorFactoryProvider = Provider<FrameProcessorFactory>(
  (ref) => VisionWorker.spawn,
);

/// Opens and closes the back camera, feeds its frames into the vision
/// pipeline and releases the camera while the app is in the background.
///
/// Several screens may use the camera at once (setup assistant, debug
/// screen on top): [start] and [stop] are counted, the camera closes when
/// the last user stops.
class CameraSession extends Notifier<CameraSessionState> {
  /// Throughput and motion figures of the running camera.
  final VisionStatsCollector stats = VisionStatsCollector();

  CameraHandle? _handle;
  FrameProcessor? _processor;
  StreamSubscription<PipelineResult>? _results;
  VisionConfig _config = const VisionConfig();
  int _users = 0;
  int _generation = 0;

  CameraService get _service => ref.read(cameraServiceProvider);

  @override
  CameraSessionState build() {
    final lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    ref.onDispose(() {
      lifecycle.dispose();
      unawaited(_release());
    });
    return const CameraSessionState(CameraStatus.idle);
  }

  /// Current vision thresholds.
  VisionConfig get config => _config;

  /// Changes the vision thresholds (debug screen).
  void updateConfig(VisionConfig config) {
    _config = config;
    _processor?.updateConfig(config);
  }

  /// A screen wants the camera.
  Future<void> start() async {
    _users++;
    if (_users == 1 || state.status == CameraStatus.error) {
      await _checkAndOpen();
    }
  }

  /// That screen does not need the camera any more.
  Future<void> stop() async {
    if (_users == 0) return;
    if (--_users > 0) return;
    await _release();
    if (ref.mounted && _users == 0) {
      state = const CameraSessionState(CameraStatus.idle);
    }
  }

  /// Asks the user for camera access (after the app explained why).
  Future<void> requestPermission() async {
    final gen = ++_generation;
    final p = await _service.requestPermission();
    if (ref.mounted && gen == _generation) await _afterPermission(p, gen);
  }

  /// Opens the system settings; access is checked again when the app comes
  /// back to the foreground.
  Future<bool> openSettings() => _service.openSettings();

  /// Tries again after an error.
  Future<void> retry() => _checkAndOpen();

  Future<void> _checkAndOpen() async {
    if (_users == 0) return;
    final gen = ++_generation;
    state = const CameraSessionState(CameraStatus.checking);
    final p = await _service.checkPermission();
    if (ref.mounted && gen == _generation) await _afterPermission(p, gen);
  }

  Future<void> _afterPermission(CameraPermission p, int gen) async {
    switch (p) {
      case CameraPermission.granted:
        await _open(gen);
      case CameraPermission.denied:
        state = const CameraSessionState(CameraStatus.needsPermission);
      case CameraPermission.permanentlyDenied:
        state = const CameraSessionState(CameraStatus.permanentlyDenied);
      case CameraPermission.restricted:
        state = const CameraSessionState(CameraStatus.restricted);
    }
  }

  Future<void> _open(int gen) async {
    if (_users == 0) return;
    state = const CameraSessionState(CameraStatus.starting);
    CameraHandle? handle;
    FrameProcessor? processor;
    try {
      handle = await _service.open();
      processor = await ref.read(frameProcessorFactoryProvider)(_config);
      if (!ref.mounted || gen != _generation || _users == 0) {
        await handle.close();
        await processor.dispose();
        return;
      }
      _handle = handle;
      _processor = processor;
      stats.reset();
      _results = processor.results.listen(stats.addResult);
      handle.startFrames(_onFrame);
      final i = handle.info;
      appLog.info(
        'camera',
        'Kamera ${i.name} gestartet, ${i.previewWidth}x${i.previewHeight}, '
            'Sensor ${i.sensorOrientation}°',
      );
      state = CameraSessionState(CameraStatus.running, handle: handle);
    } on CameraAccessDeniedException catch (e) {
      await handle?.close();
      await processor?.dispose();
      appLog.warning('camera', 'Zugriff verweigert', e);
      if (ref.mounted && gen == _generation) {
        state = const CameraSessionState(CameraStatus.needsPermission);
      }
    } on Object catch (e) {
      await handle?.close();
      await processor?.dispose();
      appLog.error('camera', 'Kamera ließ sich nicht öffnen', e);
      if (ref.mounted && gen == _generation) {
        state = CameraSessionState(CameraStatus.error, error: e);
      }
    }
  }

  void _onFrame(CameraFrame frame) {
    stats.addCameraFrame(frame.timestampMicros);
    final processor = _processor;
    if (processor == null || !processor.trySubmit(frame)) stats.addDropped();
  }

  Future<void> _release() async {
    _generation++;
    final handle = _handle;
    final processor = _processor;
    _handle = null;
    _processor = null;
    // Not awaited: cancelling may complete late and must not delay the
    // release of the camera.
    unawaited(_results?.cancel());
    _results = null;
    await handle?.close();
    await processor?.dispose();
  }

  void _onLifecycle(AppLifecycleState s) {
    switch (s) {
      case AppLifecycleState.inactive ||
          AppLifecycleState.hidden ||
          AppLifecycleState.paused:
        final status = state.status;
        if (status == CameraStatus.running ||
            status == CameraStatus.starting ||
            status == CameraStatus.checking) {
          state = const CameraSessionState(CameraStatus.paused);
          appLog.info('camera', 'App im Hintergrund, Kamera freigegeben');
          unawaited(_release());
        }
      case AppLifecycleState.resumed:
        final status = state.status;
        // Also re-check after the user went to the system settings.
        if (_users > 0 &&
            (status == CameraStatus.paused ||
                status == CameraStatus.permanentlyDenied ||
                status == CameraStatus.needsPermission)) {
          unawaited(_checkAndOpen());
        }
      case AppLifecycleState.detached:
        break;
    }
  }
}

/// The camera session.
final cameraSessionProvider =
    NotifierProvider<CameraSession, CameraSessionState>(CameraSession.new);
