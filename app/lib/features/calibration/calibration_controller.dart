import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/calibration_store.dart';

/// The calibration in use, `null` while the board is not calibrated.
///
/// The camera session follows it: with a calibration, motion only counts on
/// the board and exposure and focus are locked.
class CalibrationController extends Notifier<Calibration?> {
  @override
  Calibration? build() => null;

  /// Uses [c] (e.g. the last saved one) without saving it again.
  void use(Calibration c) {
    state = c;
    appLog.info('calibration', 'Kalibrierung vom ${c.createdAt} verwendet');
  }

  /// Uses [c] and saves it as the calibration to offer next time.
  Future<void> confirm(Calibration c) async {
    state = c;
    final bull = c.bullErrorMm;
    appLog.info(
      'calibration',
      'Kalibrierung bestätigt'
          '${bull == null ? '' : ', Bull-Abweichung ${bull.toStringAsFixed(1)} mm'}',
    );
    await ref.read(calibrationStoreProvider).save(c);
    ref.invalidate(savedCalibrationProvider);
  }

  /// Stops using the calibration (before calibrating again).
  void clear() => state = null;
}

/// The calibration in use.
final calibrationProvider =
    NotifierProvider<CalibrationController, Calibration?>(
      CalibrationController.new,
    );
