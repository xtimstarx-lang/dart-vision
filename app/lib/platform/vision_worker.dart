import 'dart:async';
import 'dart:isolate';

import 'package:dart_vision_core/dart_vision_core.dart';

import 'camera_service.dart';
import 'frame_processor.dart';

/// Runs the [VisionPipeline] in a long-lived background isolate, so image
/// processing never blocks the user interface.
///
/// Frames travel as [TransferableTypedData]: one copy of the camera buffer
/// on the UI isolate (it must be copied anyway, the camera reuses it), no
/// further copy when it arrives. While the isolate works on a frame, new
/// frames are dropped ([trySubmit] returns `false`).
class VisionWorker implements FrameProcessor {
  VisionWorker._(this._isolate, this._commands, this._replies);

  /// Starts the isolate.
  static Future<VisionWorker> spawn(VisionConfig config) async {
    final replies = ReceivePort();
    final errors = ReceivePort();
    final isolate = await Isolate.spawn(
      _main,
      (replies.sendPort, config),
      debugName: 'vision',
      onError: errors.sendPort,
      errorsAreFatal: false,
    );
    final ready = Completer<SendPort>();
    final worker = VisionWorker._(isolate, ready.future, replies);
    errors.listen((e) {
      appLog.error('vision', 'Fehler im Bildverarbeitungs-Isolate', e);
    });
    worker._errors = errors;
    replies.listen((message) {
      switch (message) {
        case final SendPort port:
          ready.complete(port);
        case final PipelineResult result:
          worker._busy = false;
          worker._results.add(result);
        case final _WorkerError e:
          worker._busy = false;
          appLog.error(
            'vision',
            'Bild konnte nicht verarbeitet werden',
            e.text,
          );
      }
    });
    worker._port = await ready.future;
    return worker;
  }

  final Isolate _isolate;
  final Future<SendPort> _commands;
  final ReceivePort _replies;
  late final ReceivePort _errors;
  SendPort? _port;
  bool _busy = false;
  bool _disposed = false;
  final StreamController<PipelineResult> _results =
      StreamController.broadcast();

  /// Whether a frame is being processed.
  bool get isBusy => _busy;

  @override
  Stream<PipelineResult> get results => _results.stream;

  @override
  bool trySubmit(CameraFrame frame) {
    final port = _port;
    if (_busy || _disposed || port == null) return false;
    _busy = true;
    port.send(
      _FrameMessage(
        width: frame.width,
        height: frame.height,
        bytesPerRow: frame.bytesPerRow,
        format: frame.format,
        timestampMicros: frame.timestampMicros,
        data: TransferableTypedData.fromList([frame.bytes]),
      ),
    );
    return true;
  }

  @override
  void updateConfig(VisionConfig config) => _port?.send(config);

  @override
  void updateRegion(List<ImagePoint>? region) =>
      _port?.send(_RegionMessage(region));

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    (await _commands).send(null);
    _replies.close();
    _errors.close();
    _isolate.kill(priority: Isolate.beforeNextEvent);
    await _results.close();
  }

  static void _main((SendPort, VisionConfig) args) {
    final (replies, config) = args;
    final commands = ReceivePort();
    final pipeline = VisionPipeline(config: config);
    replies.send(commands.sendPort);
    commands.listen((message) {
      switch (message) {
        case final _FrameMessage m:
          try {
            final bytes = m.data.materialize().asUint8List();
            final frame = grayFromCameraFrame(
              CameraFrame(
                width: m.width,
                height: m.height,
                bytesPerRow: m.bytesPerRow,
                bytes: bytes,
                format: m.format,
                timestampMicros: m.timestampMicros,
              ),
            );
            replies.send(pipeline.process(frame));
          } on Object catch (e) {
            replies.send(_WorkerError('$e'));
          }
        case final VisionConfig c:
          pipeline.config = c;
        case final _RegionMessage r:
          pipeline.region = r.region;
        case null:
          commands.close();
      }
    });
  }
}

class _FrameMessage {
  const _FrameMessage({
    required this.width,
    required this.height,
    required this.bytesPerRow,
    required this.format,
    required this.timestampMicros,
    required this.data,
  });

  final int width;
  final int height;
  final int bytesPerRow;
  final FramePixelFormat format;
  final int timestampMicros;
  final TransferableTypedData data;
}

class _WorkerError {
  const _WorkerError(this.text);
  final String text;
}

/// New motion area for the isolate (a class, because `null` means stop).
class _RegionMessage {
  const _RegionMessage(this.region);

  final List<ImagePoint>? region;
}
