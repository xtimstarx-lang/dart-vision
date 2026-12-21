import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dartvision_app/platform/camera_service.dart';
import 'package:material_ui/material_ui.dart';

/// Camera stand-in for widget tests: permissions are set by the test and
/// frames are pushed with [FakeCameraHandle.emit].
class FakeCameraService implements CameraService {
  CameraPermission permission = CameraPermission.granted;
  CameraPermission afterRequest = CameraPermission.granted;
  Object? openError;
  int requests = 0;
  int settingsOpened = 0;
  final List<FakeCameraHandle> handles = [];

  /// The most recently opened camera.
  FakeCameraHandle get handle => handles.last;

  @override
  Future<CameraPermission> checkPermission() async => permission;

  @override
  Future<CameraPermission> requestPermission() async {
    requests++;
    return permission = afterRequest;
  }

  @override
  Future<bool> openSettings() async {
    settingsOpened++;
    return true;
  }

  @override
  Future<CameraHandle> open() async {
    final error = openError;
    if (error != null) throw error;
    final h = FakeCameraHandle();
    handles.add(h);
    return h;
  }
}

class FakeCameraHandle implements CameraHandle {
  void Function(CameraFrame)? _onFrame;
  bool closed = false;

  /// Whether exposure and focus are locked.
  bool locked = false;

  /// Whether locking works on this "camera".
  bool canLock = true;

  /// Whether frames carry colour planes (constant, a light blue tint).
  bool chroma = false;

  @override
  CameraInfo get info => const CameraInfo(
    name: 'fake',
    sensorOrientation: 90,
    previewWidth: 640,
    previewHeight: 360,
  );

  @override
  Widget buildPreview() => const SizedBox(
    key: Key('fakePreview'),
    width: 180,
    height: 320,
    child: ColoredBox(color: Color(0xFF404040)),
  );

  @override
  void startFrames(void Function(CameraFrame frame) onFrame) =>
      _onFrame = onFrame;

  @override
  Future<bool> setExposureAndFocusLocked(bool locked) async {
    if (!canLock) return false;
    this.locked = locked;
    return true;
  }

  @override
  Future<void> close() async => closed = true;

  /// Delivers [frame] like the camera would (with colour planes in the
  /// Android layout if [chroma] is set).
  void emit(GrayFrame frame) {
    final cw = (frame.width + 1) ~/ 2;
    final ch = (frame.height + 1) ~/ 2;
    ChromaPlane plane(int value) => ChromaPlane(
      bytes: Uint8List(cw * ch)..fillRange(0, cw * ch, value),
      bytesPerRow: cw,
    );
    _onFrame?.call(
      CameraFrame(
        width: frame.width,
        height: frame.height,
        bytesPerRow: frame.stride,
        bytes: frame.bytes,
        format: FramePixelFormat.luminance,
        timestampMicros: frame.timestampMicros,
        u: chroma ? plane(150) : null,
        v: chroma ? plane(110) : null,
      ),
    );
  }

  /// Delivers [count] frames at 30 fps starting at [startMicros]: a uniform
  /// gray picture (SYNTHETIC), optionally with a bright block that moves
  /// 10 px per frame.
  int emitFrames(int count, {int startMicros = 0, bool moving = false}) {
    var t = startMicros;
    for (var i = 0; i < count; i++) {
      final bytes = Uint8List(320 * 180)..fillRange(0, 320 * 180, 90);
      if (moving) {
        final x0 = (i * 10) % 260;
        for (var y = 60; y < 100; y++) {
          bytes.fillRange(y * 320 + x0, y * 320 + x0 + 40, 230);
        }
      }
      emit(
        GrayFrame(width: 320, height: 180, bytes: bytes, timestampMicros: t),
      );
      t += 33333;
    }
    return t;
  }
}
