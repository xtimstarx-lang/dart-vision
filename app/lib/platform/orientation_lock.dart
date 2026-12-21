import 'dart:async';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Holds the screen in portrait while at least one camera screen is shown.
///
/// Camera frames arrive in sensor orientation; with the screen fixed in
/// portrait the turn between frame and screen is fixed too
/// ([DisplayRotation.portrait]), so taps and overlays are mapped without
/// following the device orientation. Landscape for camera screens is
/// planned once this was checked on real phones (see docs/DECISIONS.md).
class OrientationLock {
  /// Creates the lock; [apply] sets the allowed orientations (an empty list
  /// allows all).
  OrientationLock([Future<void> Function(List<DeviceOrientation>)? apply])
    : _apply = apply ?? SystemChrome.setPreferredOrientations;

  final Future<void> Function(List<DeviceOrientation>) _apply;
  int _users = 0;

  /// Whether the screen is held in portrait.
  bool get isLocked => _users > 0;

  /// One more screen needs portrait.
  void acquire() {
    if (++_users == 1) _set(const [DeviceOrientation.portraitUp]);
  }

  /// That screen is gone again.
  void release() {
    if (_users == 0) return;
    if (--_users == 0) _set(const []);
  }

  void _set(List<DeviceOrientation> orientations) {
    unawaited(
      _apply(orientations).catchError((Object e) {
        appLog.warning('screen', 'Ausrichtung nicht änderbar', e);
      }),
    );
  }
}

/// The app's [OrientationLock]; tests replace it with one that records.
final orientationLockProvider = Provider<OrientationLock>(
  (ref) => OrientationLock(),
);
