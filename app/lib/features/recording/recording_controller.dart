import 'dart:async';
import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_info.dart';
import '../../data/recording_store.dart';
import '../../platform/background.dart';
import '../../platform/device_model.dart';
import '../calibration/calibration_controller.dart';
import '../camera/camera_session.dart';

/// Where the recording mode stands.
enum RecordingStatus {
  /// Not recording.
  idle,

  /// Creating the session and taking the first reference picture.
  starting,

  /// Waiting for a throw.
  waiting,

  /// Something moves on the board.
  moving,

  /// Storing a capture.
  saving,
}

/// State of the recording mode.
class RecordingState {
  /// Creates a state.
  const RecordingState({
    this.status = RecordingStatus.idle,
    this.session,
    this.last,
    this.error,
  });

  /// Current status.
  final RecordingStatus status;

  /// The session being recorded.
  final RecordingSession? session;

  /// The most recent capture.
  final Capture? last;

  /// What went wrong last, if anything.
  final String? error;

  /// Captures so far.
  int get count => session?.captures.length ?? 0;

  /// A copy with the given values replaced.
  RecordingState copyWith({RecordingStatus? status, String? error}) =>
      RecordingState(
        status: status ?? this.status,
        session: session,
        last: last,
        error: error ?? this.error,
      );
}

/// The recording mode (spec M5): after every throw that settled (or on the
/// button), it stores the picture before and after as JPEG (the board area
/// only) and optionally the gray sequence of the last seconds. The after
/// picture becomes the before picture of the next throw.
class RecordingController extends Notifier<RecordingState> {
  final ThrowStateMachine _machine = ThrowStateMachine();
  StreamSubscription<PipelineResult>? _sub;
  YuvFrame? _reference;
  bool _keepSequence = false;
  Future<void> _queue = Future.value();

  CameraSession get _camera => ref.read(cameraSessionProvider.notifier);

  @override
  RecordingState build() {
    ref.onDispose(() => unawaited(_sub?.cancel()));
    return const RecordingState();
  }

  /// Starts a new session; needs a calibration and a running camera.
  Future<void> start({required bool keepSequence}) async {
    final calibration = ref.read(calibrationProvider);
    if (calibration == null) throw StateError('Nicht kalibriert');
    if (state.status != RecordingStatus.idle) return;
    state = const RecordingState(status: RecordingStatus.starting);
    try {
      final store = ref.read(recordingStoreProvider);
      final camera = _camera;
      final ids = [for (final s in await store.list()) s.meta.sessionId];
      final model = await ref.read(deviceModelProvider)();
      final now = DateTime.now();
      final session = RecordingSession(
        SessionMeta(
          sessionId: nextSessionId(now, ids),
          createdAt: now.toUtc(),
          appVersion: appVersion,
          deviceModel: model,
          imageWidth: calibration.imageWidth,
          imageHeight: calibration.imageHeight,
          displayQuarterTurns: camera.displayRotation?.quarterTurns ?? 0,
          calibration: calibration,
          visionConfig: camera.config,
          hFovDegrees: camera.config.hFovDegrees,
        ),
      );
      await store.save(session);
      _keepSequence = keepSequence;
      camera.setKeepSequence(keepSequence);
      _machine
        ..config = camera.config
        ..reset();
      _reference = await camera.captureColorFrame();
      if (!ref.mounted) return;
      _sub = camera.results.listen(_onResult);
      state = RecordingState(status: RecordingStatus.waiting, session: session);
      appLog.info('recording', 'Aufnahme ${session.meta.sessionId} gestartet');
    } on Object catch (e) {
      appLog.error('recording', 'Aufnahme ließ sich nicht starten', e);
      if (ref.mounted) state = RecordingState(error: '$e');
    }
  }

  /// Captures now, without waiting for motion.
  void captureNow() {
    if (state.session == null) return;
    _machine.reset();
    _enqueue(CaptureTrigger.manual, null);
  }

  /// Ends the session; returns its id (or `null` if none was running).
  Future<String?> stop() async {
    final id = state.session?.meta.sessionId;
    // Not awaited: the future of cancel() may only complete late (and
    // never in tests), and no result arrives after it anyway.
    unawaited(_sub?.cancel());
    _sub = null;
    await _queue;
    _reference = null;
    if (!ref.mounted) return id;
    _camera.setKeepSequence(false);
    state = const RecordingState();
    ref.invalidate(recordingSessionsProvider);
    if (id != null) appLog.info('recording', 'Aufnahme $id beendet');
    return id;
  }

  void _onResult(PipelineResult r) {
    switch (_machine.update(r.motion)) {
      case MotionStarted():
        if (state.status == RecordingStatus.waiting) {
          state = state.copyWith(status: RecordingStatus.moving);
        }
      case final MotionSettled s:
        _enqueue(CaptureTrigger.motion, s);
      case null:
        break;
    }
  }

  /// Captures one after the other, so a quick second throw is not lost
  /// while the first is still being stored.
  void _enqueue(CaptureTrigger trigger, MotionSettled? settled) {
    _queue = _queue.then((_) => _capture(trigger, settled));
  }

  Future<void> _capture(CaptureTrigger trigger, MotionSettled? settled) async {
    final session = state.session;
    if (session == null || !ref.mounted) return;
    state = state.copyWith(status: RecordingStatus.saving);
    final sid = session.meta.sessionId;
    final watch = Stopwatch()..start();
    try {
      final camera = _camera;
      final after = await camera.captureColorFrame();
      final sequence = _keepSequence
          ? await camera.takeSequence()
          : const <GrayFrame>[];
      final before = _reference ?? after;
      final run = ref.read(backgroundProvider);
      final found = await _detect(run, before.y, after.y, session.meta);
      final latency = settled == null
          ? null
          : session.meta.visionConfig.settleMicros ~/ 1000 +
                watch.elapsedMilliseconds;
      // Also the space in front of the board, where darts reach.
      final crop = CropRect.aroundBoard(session.meta.calibration).union(
        BoardView(
          session.meta.calibration,
          hFovDegrees: session.meta.hFovDegrees,
        ).crop,
      );
      final jpegs = await _encode(run, before, after, crop);
      final id = session.nextId;
      final capture = Capture(
        id: id,
        timestamp: DateTime.now().toUtc(),
        trigger: trigger,
        crop: crop,
        sequence: sequence.isEmpty
            ? null
            : 'sequences/${id.toString().padLeft(6, '0')}',
        motionMillis: settled == null ? null : settled.durationMicros ~/ 1000,
        longMotion: settled?.long ?? false,
        predictions: [
          for (final d in found) d.toPrediction(latencyMs: latency),
        ],
      );
      final store = ref.read(recordingStoreProvider);
      await store.writeFile(sid, capture.frameBefore, jpegs[0]);
      await store.writeFile(sid, capture.frameAfter, jpegs[1]);
      if (sequence.isNotEmpty) {
        final files = sequenceFiles(
          sequence,
          metadata: {
            'sessionId': sid,
            'captureId': id,
            'frameWidth': after.y.width,
            'frameHeight': after.y.height,
          },
        );
        for (final MapEntry(:key, :value) in files.entries) {
          await store.writeFile(sid, '${capture.sequence}/$key', value);
        }
      }
      session.captures.add(capture);
      await store.save(session);
      _reference = after;
      if (!ref.mounted) return;
      state = RecordingState(
        status: RecordingStatus.waiting,
        session: session,
        last: capture,
      );
    } on Object catch (e) {
      appLog.error('recording', 'Aufnahme fehlgeschlagen', e);
      if (ref.mounted) {
        state = state.copyWith(status: RecordingStatus.waiting, error: '$e');
      }
    }
  }

  /// The dart detection on the pictures before and after, so that the
  /// labels later show how good it was. In the background like [_encode].
  static Future<List<DetectedDart>> _detect(
    BackgroundRunner run,
    GrayFrame before,
    GrayFrame after,
    SessionMeta meta,
  ) => run(() {
    final view = BoardView(meta.calibration, hFovDegrees: meta.hFovDegrees);
    return ClassicDetector(
      view,
      config: meta.visionConfig,
    ).analyze(view.cropOf(before), view.cropOf(after)).darts;
  });

  /// JPEG encoding in the background. A static method, so the closure
  /// carries nothing but the two frames and the crop into the isolate.
  static Future<List<Uint8List>> _encode(
    BackgroundRunner run,
    YuvFrame before,
    YuvFrame after,
    CropRect crop,
  ) => run(() => [before.encodeJpeg(crop), after.encodeJpeg(crop)]);
}

/// The recording mode.
final recordingProvider = NotifierProvider<RecordingController, RecordingState>(
  RecordingController.new,
);
