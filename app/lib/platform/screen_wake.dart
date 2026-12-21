import 'dart:async';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the display on while at least one screen asks for it.
class ScreenWake {
  /// Creates the service; [setEnabled] switches the system wake lock.
  ScreenWake([Future<void> Function(bool on)? setEnabled])
    : _setEnabled = setEnabled ?? ((on) => WakelockPlus.toggle(enable: on));

  final Future<void> Function(bool on) _setEnabled;
  int _users = 0;

  /// Number of screens currently asking to keep the display on.
  int get users => _users;

  /// One more screen wants the display on.
  void acquire() {
    if (++_users == 1) _apply(true);
  }

  /// That screen is gone again.
  void release() {
    if (_users == 0) return;
    if (--_users == 0) _apply(false);
  }

  void _apply(bool on) {
    unawaited(
      _setEnabled(on).catchError((Object e) {
        appLog.warning('screen', 'Bildschirm-Sperre nicht änderbar', e);
      }),
    );
  }
}

/// The app's [ScreenWake]; tests replace it with one that does nothing.
final screenWakeProvider = Provider<ScreenWake>((ref) => ScreenWake());

/// Keeps the display on while this widget is shown (during a match and
/// while the camera runs; the phone lies far away from the thrower).
class KeepScreenOn extends ConsumerStatefulWidget {
  /// Wraps [child].
  const KeepScreenOn({super.key, required this.child});

  /// The screen content.
  final Widget child;

  @override
  ConsumerState<KeepScreenOn> createState() => _KeepScreenOnState();
}

class _KeepScreenOnState extends ConsumerState<KeepScreenOn> {
  late final ScreenWake _wake = ref.read(screenWakeProvider);

  @override
  void initState() {
    super.initState();
    _wake.acquire();
  }

  @override
  void dispose() {
    _wake.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
