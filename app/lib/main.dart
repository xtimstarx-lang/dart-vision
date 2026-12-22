import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/calibration_store.dart';
import 'data/match_repository.dart';
import 'data/recording_store.dart';
import 'data/settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final docs = await getApplicationDocumentsDirectory();
  final repository = MatchRepository(Directory('${docs.path}/matches'));
  final calibrations = CalibrationStore(File('${docs.path}/calibration.json'));
  final temp = await getTemporaryDirectory();
  final recordings = FileRecordingStore(
    Directory('${docs.path}/recordings'),
    Directory('${temp.path}/share'),
  );
  final settings = SettingsStore(File('${docs.path}/settings.json'));
  final initialSettings = await settings.load();
  runApp(
    ProviderScope(
      overrides: [
        matchRepositoryProvider.overrideWithValue(repository),
        calibrationStoreProvider.overrideWithValue(calibrations),
        recordingStoreProvider.overrideWithValue(recordings),
        settingsStoreProvider.overrideWithValue(settings),
        initialSettingsProvider.overrideWithValue(initialSettings),
      ],
      child: const DartVisionApp(),
    ),
  );
}
