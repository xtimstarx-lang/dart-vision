import 'dart:async';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runs a computation away from the UI thread.
typedef BackgroundRunner = Future<R> Function<R>(
  FutureOr<R> Function() computation,
);

/// Runs heavy one-off work (JPEG encoding) in a short-lived isolate; tests
/// run it directly.
final backgroundProvider = Provider<BackgroundRunner>((ref) => Isolate.run);
