import 'dart:convert';
import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dartvision_app/app.dart';
import 'package:dartvision_app/data/calibration_store.dart';
import 'package:dartvision_app/data/match_repository.dart';
import 'package:dartvision_app/data/recording_store.dart';
import 'package:dartvision_app/data/settings_store.dart';
import 'package:dartvision_app/features/camera/camera_session.dart';
import 'package:dartvision_app/platform/background.dart';
import 'package:dartvision_app/platform/device_model.dart';
import 'package:dartvision_app/platform/frame_processor.dart';
import 'package:dartvision_app/platform/orientation_lock.dart';
import 'package:dartvision_app/platform/screen_wake.dart';
import 'package:dartvision_app/platform/share_service.dart';
import 'package:dartvision_app/platform/speech_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_camera.dart';

/// Keeps matches in memory. Every save goes through JSON, so the widget
/// tests also cover serialisation. Real file access does not work inside
/// widget tests (they run in fake time).
class MemoryMatchRepository extends MatchRepository {
  MemoryMatchRepository() : super(Directory('unused'));

  final Map<String, Map<String, Object?>> files = {};

  @override
  Future<void> save(StoredMatch m) async {
    files[m.id] = jsonDecode(jsonEncode(m.toJson())) as Map<String, Object?>;
  }

  @override
  Future<List<StoredMatch>> loadAll() async =>
      [for (final json in files.values) StoredMatch.fromJson(json)]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<void> delete(String id) async => files.remove(id);
}

/// Keeps the calibration in memory, as JSON like the real store.
class MemoryCalibrationStore extends CalibrationStore {
  MemoryCalibrationStore([this.json]) : super(File('unused'));

  Map<String, Object?>? json;
  int saves = 0;

  @override
  Future<Calibration?> load() async {
    final j = json;
    return j == null ? null : Calibration.fromJson(j);
  }

  @override
  Future<void> save(Calibration c) async {
    saves++;
    json = jsonDecode(jsonEncode(c.toJson())) as Map<String, Object?>;
  }
}

/// Keeps the settings in memory, as JSON like the real store.
class MemorySettingsStore extends SettingsStore {
  MemorySettingsStore() : super(File('unused'));

  Map<String, Object?>? json;

  @override
  Future<void> save(AppSettings s) async =>
      json = jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>;
}

/// Records what the app says.
class FakeSpeechService implements SpeechService {
  final List<String> said = [];

  /// Whether the "phone" can speak German.
  bool works = true;

  @override
  Future<bool> speak(String text) async {
    if (works) said.add(text);
    return works;
  }

  @override
  Future<void> stop() async {}
}

/// Keeps recording sessions and their files in memory; sessions go through
/// JSON like on the phone. Exports are only recorded (the real ZIP is
/// covered by the unit tests of [FileRecordingStore]).
class MemoryRecordingStore implements RecordingStore {
  final Map<String, Map<String, Object?>> sessions = {};
  final Map<String, Map<String, Uint8List>> files = {};
  final List<(String, String)> exports = [];
  final Map<String, Uint8List> shared = {};

  @override
  Future<List<RecordingSession>> list() async =>
      [for (final id in sessions.keys) (await load(id))!]
        ..sort((a, b) => b.meta.createdAt.compareTo(a.meta.createdAt));

  @override
  Future<RecordingSession?> load(String id) async {
    final json = sessions[id];
    return json == null ? null : RecordingSession.fromJson(json);
  }

  @override
  Future<void> save(RecordingSession session) async {
    sessions[session.meta.sessionId] =
        jsonDecode(jsonEncode(session.toJson())) as Map<String, Object?>;
  }

  @override
  Future<void> writeFile(String sessionId, String path, Uint8List bytes) async {
    (files[sessionId] ??= {})[path] = bytes;
  }

  @override
  Future<Uint8List?> readFile(String sessionId, String path) async =>
      files[sessionId]?[path];

  @override
  Future<void> deleteFiles(String sessionId, List<String> paths) async {
    files[sessionId]?.removeWhere(
      (k, _) => paths.any((p) => k == p || k.startsWith('$p/')),
    );
  }

  @override
  Future<void> delete(String sessionId) async {
    sessions.remove(sessionId);
    files.remove(sessionId);
  }

  @override
  Future<String> exportZip(RecordingSession session, String fileName) async {
    exports.add((session.meta.sessionId, fileName));
    return '/share/$fileName';
  }

  @override
  Future<String> writeShareFile(String fileName, Uint8List bytes) async {
    shared[fileName] = bytes;
    return '/share/$fileName';
  }
}

/// Records what the app hands to the share dialog.
class FakeShareService implements ShareService {
  final List<(List<String>, String?)> calls = [];

  @override
  Future<void> shareFiles(List<String> paths, {String? subject}) async =>
      calls.add((paths, subject));
}

/// Records the orientations the app asks for.
class RecordingOrientation {
  final List<List<DeviceOrientation>> calls = [];
  late final OrientationLock lock = OrientationLock((o) async => calls.add(o));
}

/// The app wired to [repo] and, optionally, a fake [camera], a calibration
/// store, a recording store, a share recorder, an orientation recorder, a
/// speech recorder and [settings] (saved to [settingsStore]).
/// Frames are processed synchronously, background work runs inline, the
/// phone model is "Testgerät" and the screen wake lock does nothing.
Widget testApp(
  MatchRepository repo, {
  FakeCameraService? camera,
  CalibrationStore? calibrations,
  RecordingStore? recordings,
  ShareService? share,
  RecordingOrientation? orientation,
  List<InlineFrameProcessor>? processors,
  SpeechService? speech,
  AppSettings settings = const AppSettings(),
  SettingsStore? settingsStore,
}) => ProviderScope(
  overrides: [
    matchRepositoryProvider.overrideWithValue(repo),
    calibrationStoreProvider.overrideWithValue(
      calibrations ?? MemoryCalibrationStore(),
    ),
    recordingStoreProvider.overrideWithValue(
      recordings ?? MemoryRecordingStore(),
    ),
    shareServiceProvider.overrideWithValue(share ?? FakeShareService()),
    speechServiceProvider.overrideWithValue(speech ?? FakeSpeechService()),
    settingsStoreProvider.overrideWithValue(
      settingsStore ?? MemorySettingsStore(),
    ),
    initialSettingsProvider.overrideWithValue(settings),
    deviceModelProvider.overrideWithValue(() async => 'Testgerät'),
    backgroundProvider.overrideWithValue(<R>(job) async => job()),
    cameraServiceProvider.overrideWithValue(camera ?? FakeCameraService()),
    frameProcessorFactoryProvider.overrideWithValue((config) async {
      final p = InlineFrameProcessor(config);
      processors?.add(p);
      return p;
    }),
    screenWakeProvider.overrideWithValue(ScreenWake((_) async {})),
    orientationLockProvider.overrideWithValue(
      (orientation ?? RecordingOrientation()).lock,
    ),
  ],
  child: const DartVisionApp(),
);

/// A typical phone screen in portrait (360 × 780 logical pixels).
void usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Scrolls the widget with [key] into view and taps it.
Future<void> tapKey(WidgetTester tester, String key, {Finder? within}) async {
  var finder = find.byKey(Key(key));
  if (within != null) {
    finder = find.descendant(of: within, matching: finder);
  }
  await tapFinder(tester, finder);
}

/// Scrolls the button labelled [text] into view and taps it.
Future<void> tapText(WidgetTester tester, String text) =>
    tapFinder(tester, find.text(text));

/// Taps [finder], scrolling the page first if the widget is off-screen
/// (lists only build what is near the visible area).
Future<void> tapFinder(WidgetTester tester, Finder finder) async {
  await _show(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Scrolls the page until the widget with [key] is visible.
Future<void> showKey(WidgetTester tester, String key) =>
    _show(tester, find.byKey(Key(key)));

Future<void> _show(WidgetTester tester, Finder finder) async {
  final list = find
      .byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      )
      .last;
  if (finder.evaluate().isEmpty) {
    // It may be above: look from the top.
    tester.state<ScrollableState>(list).position.jumpTo(0);
    await tester.pumpAndSettle();
  }
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200, scrollable: list);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// Enters darts like `'T20 S5 D12 25 Bull Miss'` on the key grid.
Future<void> throwOnGrid(
  WidgetTester tester,
  String darts, {
  Finder? within,
}) async {
  for (final dart in darts.split(' ')) {
    switch (dart) {
      case 'Miss':
        await tapKey(tester, 'gridMiss', within: within);
      case 'Bull':
        await tapKey(tester, 'gridBull', within: within);
      case '25':
        await tapKey(tester, 'grid25', within: within);
      default:
        final multiplier = switch (dart[0]) {
          'S' => 'gridSingle',
          'D' => 'gridDouble',
          'T' => 'gridTriple',
          _ => throw ArgumentError(dart),
        };
        await tapKey(tester, multiplier, within: within);
        await tapKey(tester, 'grid${dart.substring(1)}', within: within);
    }
  }
}

/// Text of the widget with [key].
String textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;
