import 'dart:async';

import 'package:camera/camera.dart';
import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import 'camera_service.dart';

/// [CameraService] backed by the `camera` and `permission_handler` plugins.
class PluginCameraService implements CameraService {
  @override
  Future<CameraPermission> checkPermission() async =>
      _map(await ph.Permission.camera.status);

  @override
  Future<CameraPermission> requestPermission() async =>
      _map(await ph.Permission.camera.request());

  @override
  Future<bool> openSettings() => ph.openAppSettings();

  static CameraPermission _map(ph.PermissionStatus s) => switch (s) {
    ph.PermissionStatus.granted ||
    ph.PermissionStatus.limited => CameraPermission.granted,
    ph.PermissionStatus.permanentlyDenied => CameraPermission.permanentlyDenied,
    ph.PermissionStatus.restricted => CameraPermission.restricted,
    _ => CameraPermission.denied,
  };

  @override
  Future<CameraHandle> open() async {
    final cameras = await availableCameras();
    final back = cameras
        .where((c) => c.lensDirection == CameraLensDirection.back)
        .firstOrNull;
    if (back == null) throw NoBackCameraException();

    // 720p is enough for motion (measured at 1/4 resolution) and keeps the
    // copy per frame small. 1080p would show the tip in more detail but more
    // than double the time per throw; to be decided with real recordings
    // (docs/DECISIONS.md, M6).
    final controller = CameraController(
      back,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    try {
      await controller.initialize();
    } on CameraException catch (e) {
      await controller.dispose();
      if (e.code.startsWith('CameraAccess')) {
        throw CameraAccessDeniedException(e.code);
      }
      rethrow;
    }
    try {
      await controller.setFlashMode(FlashMode.off);
    } on CameraException catch (e) {
      appLog.warning('camera', 'Blitz ließ sich nicht ausschalten', e);
    }
    return _PluginCameraHandle(controller);
  }
}

class _PluginCameraHandle implements CameraHandle {
  _PluginCameraHandle(this._controller);

  final CameraController _controller;

  /// One clock for all cameras: frame times must not jump back when the
  /// camera is opened again after a pause.
  static final Stopwatch _clock = Stopwatch()..start();

  @override
  CameraInfo get info {
    final size = _controller.value.previewSize;
    return CameraInfo(
      name: _controller.description.name,
      sensorOrientation: _controller.description.sensorOrientation,
      previewWidth: size?.width.round() ?? 0,
      previewHeight: size?.height.round() ?? 0,
    );
  }

  @override
  Widget buildPreview() => CameraPreview(_controller);

  @override
  void startFrames(void Function(CameraFrame frame) onFrame) {
    unawaited(
      _controller.startImageStream((image) {
        final planes = image.planes;
        final plane = planes.first;
        final bgra = image.format.group == ImageFormatGroup.bgra8888;
        ChromaPlane? u;
        ChromaPlane? v;
        if (!bgra && planes.length >= 3) {
          // Android YUV_420_888: separate U and V planes (pixel stride 1 or
          // 2).
          u = _chroma(planes[1]);
          v = _chroma(planes[2]);
        } else if (!bgra && planes.length == 2) {
          // iOS NV12: one plane with U and V interleaved.
          u = _chroma(planes[1], interleaved: true);
          v = _chroma(planes[1], interleaved: true, offset: 1);
        }
        onFrame(
          CameraFrame(
            width: image.width,
            height: image.height,
            bytesPerRow: plane.bytesPerRow,
            bytes: plane.bytes,
            format: bgra ? FramePixelFormat.bgra : FramePixelFormat.luminance,
            timestampMicros: _clock.elapsedMicroseconds,
            u: u,
            v: v,
          ),
        );
      }),
    );
  }

  static ChromaPlane _chroma(
    Plane p, {
    bool interleaved = false,
    int offset = 0,
  }) => ChromaPlane(
    bytes: p.bytes,
    bytesPerRow: p.bytesPerRow,
    bytesPerPixel: interleaved ? 2 : (p.bytesPerPixel ?? 1),
    offset: offset,
  );

  @override
  Future<bool> setExposureAndFocusLocked(bool locked) async {
    var ok = true;
    try {
      await _controller.setExposureMode(
        locked ? ExposureMode.locked : ExposureMode.auto,
      );
    } on CameraException catch (e) {
      ok = false;
      appLog.warning('camera', 'Belichtung ließ sich nicht umstellen', e);
    }
    try {
      await _controller.setFocusMode(
        locked ? FocusMode.locked : FocusMode.auto,
      );
    } on CameraException catch (e) {
      ok = false;
      appLog.warning('camera', 'Fokus ließ sich nicht umstellen', e);
    }
    return ok;
  }

  @override
  Future<void> close() async {
    try {
      if (_controller.value.isStreamingImages) {
        await _controller.stopImageStream();
      }
    } on CameraException catch (e) {
      appLog.warning('camera', 'Bildstrom ließ sich nicht stoppen', e);
    }
    await _controller.dispose();
  }
}
