import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/calibration_store.dart';
import 'data/match_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final docs = await getApplicationDocumentsDirectory();
  final repository = MatchRepository(Directory('${docs.path}/matches'));
  final calibrations = CalibrationStore(File('${docs.path}/calibration.json'));
  runApp(
    ProviderScope(
      overrides: [
        matchRepositoryProvider.overrideWithValue(repository),
        calibrationStoreProvider.overrideWithValue(calibrations),
      ],
      child: const DartVisionApp(),
    ),
  );
}
