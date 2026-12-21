import 'dart:async';
import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../platform/camera_service.dart';
import '../../platform/frame_processor.dart';
import '../../platform/plugin_camera_service.dart';
import '../../platform/vision_worker.dart';
import '../calibration/calibration_controller.dart';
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
/// It follows [calibrationProvider]: with a calibration, motion only counts
/// on the board and exposure and focus are locked (again after every
/// restart of the camera).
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
  int? _frameWidth;
  int? _frameHeight;
  Completer<GrayFrame>? _capture;
  Completer<YuvFrame>? _colorCapture;
  Calibration? _calibration;
  bool _exposureLocked = false;
  bool _keepSequence = false;
  final StreamController<PipelineResult> _resultsOut =
      StreamController.broadcast(sync: true);

  CameraService get _service => ref.read(cameraServiceProvider);

  @override
  CameraSessionState build() {
    final lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    _calibration = ref.read(calibrationProvider);
    ref.listen(calibrationProvider, (_, next) => _applyCalibration(next));
    ref.onDispose(() {
      lifecycle.dispose();
      unawaited(_resultsOut.close());
      unawaited(_release());
    });
    return const CameraSessionState(CameraStatus.idle);
  }

  /// Current vision thresholds.
  VisionConfig get config => _config;

  /// Size of the latest camera frame (sensor orientation), `null` before
  /// the first frame.
  (int, int)? get frameSize {
    final w = _frameWidth;
    final h = _frameHeight;
    return w == null || h == null ? null : (w, h);
  }

  /// How camera frames are turned for the screen (held in portrait), `null`
  /// before the first frame.
  DisplayRotation? get displayRotation {
    final handle = _handle;
    final size = frameSize;
    if (handle == null || size == null) return null;
    return DisplayRotation.portrait(
      frameWidth: size.$1,
      frameHeight: size.$2,
      sensorOrientation: handle.info.sensorOrientation,
    );
  }

  /// Whether exposure and focus are locked right now.
  bool get exposureLocked => _exposureLocked;

  /// A copy of the next camera frame in full resolution, e.g. to calibrate
  /// on a frozen picture. Fails if the camera stops first.
  Future<GrayFrame> captureFrame() {
    if (state.status != CameraStatus.running) {
      return Future.error(StateError('Kamera läuft nicht'));
    }
    return (_capture ??= Completer<GrayFrame>()).future;
  }

  /// Like [captureFrame], with the colour planes if the camera delivers
  /// them (for the pictures of the recording mode).
  Future<YuvFrame> captureColorFrame() {
    if (state.status != CameraStatus.running) {
      return Future.error(StateError('Kamera läuft nicht'));
    }
    return (_colorCapture ??= Completer<YuvFrame>()).future;
  }

  /// The pipeline result of every processed frame, across camera restarts.
  Stream<PipelineResult> get results => _resultsOut.stream;

  /// Keeps the shrunk frames of the last seconds for recordings.
  void setKeepSequence(bool keep) {
    _keepSequence = keep;
    _processor?.setKeepSequence(keep);
  }

  /// The kept frames (see [setKeepSequence]).
  Future<List<GrayFrame>> takeSequence() async =>
      await _processor?.takeSequence() ?? const [];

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
      _results = processor.results.listen((r) {
        stats.addResult(r);
        _resultsOut.add(r);
      });
      processor
        ..updateRegion(_regionOf(_calibration))
        ..setKeepSequence(_keepSequence);
      handle.startFrames(_onFrame);
      if (_calibration != null) unawaited(_setLocked(handle, true));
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
    _frameWidth = frame.width;
    _frameHeight = frame.height;
    final capture = _capture;
    if (capture != null) {
      _capture = null;
      capture.complete(_copyOf(frame));
    }
    final colorCapture = _colorCapture;
    if (colorCapture != null) {
      _colorCapture = null;
      colorCapture.complete(_colorCopyOf(frame));
    }
    stats.addCameraFrame(frame.timestampMicros);
    final processor = _processor;
    if (processor == null || !processor.trySubmit(frame)) stats.addDropped();
  }

  /// A packed copy: the camera reuses the frame's buffer afterwards.
  static GrayFrame _copyOf(CameraFrame frame) {
    final gray = grayFromCameraFrame(frame);
    final packed = gray.packed();
    if (!identical(packed, gray)) return packed;
    return GrayFrame(
      width: gray.width,
      height: gray.height,
      bytes: Uint8List.fromList(gray.bytes),
      timestampMicros: gray.timestampMicros,
    );
  }

  /// A packed copy with colour planes (gray for BGRA frames).
  static YuvFrame _colorCopyOf(CameraFrame frame) {
    final y = _copyOf(frame);
    final u = frame.u;
    final v = frame.v;
    if (u == null || v == null || frame.format != FramePixelFormat.luminance) {
      return YuvFrame(y: y);
    }
    final w = (frame.width + 1) ~/ 2;
    final h = (frame.height + 1) ~/ 2;
    Uint8List pack(ChromaPlane p) => packChromaPlane(
      p.bytes,
      width: w,
      height: h,
      rowStride: p.bytesPerRow,
      pixelStride: p.bytesPerPixel,
      offset: p.offset,
    );
    return YuvFrame(y: y, u: pack(u), v: pack(v));
  }

  /// The board outline (number ring included) in frame pixels.
  static List<ImagePoint>? _regionOf(Calibration? c) =>
      c?.outline(Calibration.motionRegionRadiusMm);

  void _applyCalibration(Calibration? c) {
    _calibration = c;
    _processor?.updateRegion(_regionOf(c));
    final handle = _handle;
    if (handle != null) unawaited(_setLocked(handle, c != null));
  }

  Future<void> _setLocked(CameraHandle handle, bool locked) async {
    final ok = await handle.setExposureAndFocusLocked(locked);
    if (!ref.mounted || !identical(handle, _handle)) return;
    _exposureLocked = locked && ok;
    if (locked && !ok) {
      // The motion measurement removes global brightness changes anyway
      // (median shift), so this only costs some robustness.
      appLog.warning(
        'camera',
        'Belichtung oder Fokus nicht gesperrt; Helligkeitsänderungen werden '
            'bei der Bewegungsmessung ausgeglichen',
      );
    }
  }

  Future<void> _release() async {
    _generation++;
    final handle = _handle;
    final processor = _processor;
    _handle = null;
    _processor = null;
    _frameWidth = null;
    _frameHeight = null;
    _exposureLocked = false;
    final capture = _capture;
    _capture = null;
    capture?.completeError(StateError('Kamera wurde geschlossen'));
    final colorCapture = _colorCapture;
    _colorCapture = null;
    colorCapture?.completeError(StateError('Kamera wurde geschlossen'));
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
