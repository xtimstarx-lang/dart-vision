import 'dart:convert';
import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps the last confirmed calibration as a JSON file (matrix, image size,
/// tapped points, time), so it can be offered again at the next start.
class CalibrationStore {
  /// Creates a store that writes [file].
  CalibrationStore(this.file);

  /// The JSON file.
  final File file;

  /// The saved calibration, or `null` if there is none or it is unreadable.
  Future<Calibration?> load() async {
    if (!await file.exists()) return null;
    try {
      final json = jsonDecode(await file.readAsString());
      return Calibration.fromJson(json as Map<String, Object?>);
    } on Object catch (e) {
      // A damaged file must not break the app; the user calibrates again.
      appLog.warning('calibration', 'Gespeicherte Kalibrierung unlesbar', e);
      return null;
    }
  }

  /// Saves [c], replacing the previous calibration. Writes a temporary file
  /// first so a crash cannot leave half a file behind.
  Future<void> save(Calibration c) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(c.toJson()), flush: true);
    await tmp.rename(file.path);
  }
}

/// The calibration store; overridden in `main` with the app's documents
/// folder and in tests with an in-memory store.
final calibrationStoreProvider = Provider<CalibrationStore>(
  (ref) => throw UnimplementedError('calibrationStoreProvider not overridden'),
);

/// The last saved calibration.
final savedCalibrationProvider = FutureProvider<Calibration?>(
  (ref) => ref.watch(calibrationStoreProvider).load(),
);
