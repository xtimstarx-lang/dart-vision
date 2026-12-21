import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Whether the app may use the camera.
enum CameraPermission {
  /// Allowed.
  granted,

  /// Not (yet) allowed; the app may ask.
  denied,

  /// Refused for good: only the system settings can change it.
  permanentlyDenied,

  /// Blocked by the system, e.g. parental controls.
  restricted,
}

/// Pixel layout of a [CameraFrame].
enum FramePixelFormat {
  /// One byte of brightness per pixel (Y plane of YUV 4:2:0).
  luminance,

  /// Four bytes per pixel, blue-green-red-alpha.
  bgra,
}

/// A colour plane (U or V) of a YUV 4:2:0 camera frame, at half resolution.
class ChromaPlane {
  /// Creates a plane.
  const ChromaPlane({
    required this.bytes,
    required this.bytesPerRow,
    this.bytesPerPixel = 1,
    this.offset = 0,
  });

  /// Pixel data (may be shared with the other colour plane).
  final Uint8List bytes;

  /// Bytes per row including padding.
  final int bytesPerRow;

  /// 1 for planar layouts, 2 when U and V are interleaved.
  final int bytesPerPixel;

  /// Index of the first sample in [bytes].
  final int offset;
}

/// One frame straight from the camera.
///
/// [bytes] belongs to the camera and is only valid during the frame
/// callback: whoever wants to keep it must copy it right away.
class CameraFrame {
  /// Creates a frame.
  const CameraFrame({
    required this.width,
    required this.height,
    required this.bytesPerRow,
    required this.bytes,
    required this.format,
    required this.timestampMicros,
    this.u,
    this.v,
  });

  /// Width in pixels (sensor orientation).
  final int width;

  /// Height in pixels (sensor orientation).
  final int height;

  /// Bytes per row including padding.
  final int bytesPerRow;

  /// Pixel data of the first plane.
  final Uint8List bytes;

  /// Pixel layout.
  final FramePixelFormat format;

  /// Arrival time in microseconds since the camera was opened.
  final int timestampMicros;

  /// Blue difference plane of a YUV frame, if the camera delivered it.
  final ChromaPlane? u;

  /// Red difference plane of a YUV frame, if the camera delivered it.
  final ChromaPlane? v;
}

/// Facts about the opened camera, shown in the debug screen.
class CameraInfo {
  /// Creates the info.
  const CameraInfo({
    required this.name,
    required this.sensorOrientation,
    required this.previewWidth,
    required this.previewHeight,
  });

  /// Camera id from the system.
  final String name;

  /// Rotation of the sensor relative to the phone's natural orientation, in
  /// degrees (usually 90 on Android back cameras).
  final int sensorOrientation;

  /// Preview width in pixels (sensor orientation).
  final int previewWidth;

  /// Preview height in pixels (sensor orientation).
  final int previewHeight;
}

/// An opened camera.
abstract class CameraHandle {
  /// Facts about the camera.
  CameraInfo get info;

  /// The live preview.
  Widget buildPreview();

  /// Starts delivering frames to [onFrame], on the UI isolate.
  void startFrames(void Function(CameraFrame frame) onFrame);

  /// Locks (or releases) exposure and focus, so the automatic does not
  /// change the picture after calibration. Returns `false` when the camera
  /// does not support it.
  Future<bool> setExposureAndFocusLocked(bool locked);

  /// Stops frames and releases the camera.
  Future<void> close();
}

/// Thrown by [CameraService.open] when the phone has no back camera.
class NoBackCameraException implements Exception {
  @override
  String toString() => 'Keine Rückkamera gefunden';
}

/// Thrown by [CameraService.open] when the system refuses access.
class CameraAccessDeniedException implements Exception {
  /// Creates the exception.
  const CameraAccessDeniedException(this.code);

  /// Code from the camera plugin.
  final String code;

  @override
  String toString() => 'Kamerazugriff verweigert ($code)';
}

/// Access to the phone camera. The app uses the plugin implementation; tests
/// use a fake.
abstract class CameraService {
  /// Current permission, without asking.
  Future<CameraPermission> checkPermission();

  /// Asks the user (if the system still allows asking).
  Future<CameraPermission> requestPermission();

  /// Opens the app's page in the system settings.
  Future<bool> openSettings();

  /// Opens the back camera.
  Future<CameraHandle> open();
}
