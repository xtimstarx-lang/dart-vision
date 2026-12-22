import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the user chose in the settings; kept between starts of the app.
class AppSettings {
  /// Creates settings; the defaults apply to a fresh installation.
  const AppSettings({
    this.speech = true,
    this.cameraInput = false,
    this.vision = const VisionConfig(),
  });

  /// Restores settings from [toJson].
  factory AppSettings.fromJson(Map<String, Object?> json) => AppSettings(
    speech: json['speech'] != false,
    cameraInput: json['cameraInput'] == true,
    vision: VisionConfig.fromJson(
      (json['vision'] as Map<String, Object?>?) ?? const {},
    ),
  );

  /// Announce the score of every turn.
  final bool speech;

  /// Matches start with the camera as input.
  final bool cameraInput;

  /// Thresholds of the image processing.
  final VisionConfig vision;

  /// A copy with the given values replaced.
  AppSettings copyWith({
    bool? speech,
    bool? cameraInput,
    VisionConfig? vision,
  }) => AppSettings(
    speech: speech ?? this.speech,
    cameraInput: cameraInput ?? this.cameraInput,
    vision: vision ?? this.vision,
  );

  /// JSON representation. Of [vision] only the changed values are stored,
  /// so that better defaults of a later version take effect.
  Map<String, Object?> toJson() {
    final defaults = const VisionConfig().toJson();
    return {
      'speech': speech,
      'cameraInput': cameraInput,
      'vision': {
        for (final MapEntry(:key, :value) in vision.toJson().entries)
          if (value != defaults[key]) key: value,
      },
    };
  }
}

/// Keeps the settings as a JSON file.
class SettingsStore {
  /// Creates a store that writes [file].
  SettingsStore(this.file);

  /// The JSON file.
  final File file;

  /// The saved settings; the defaults if there are none or they cannot be
  /// read.
  Future<AppSettings> load() async {
    if (!await file.exists()) return const AppSettings();
    try {
      final json = jsonDecode(await file.readAsString());
      return AppSettings.fromJson(json as Map<String, Object?>);
    } on Object catch (e) {
      appLog.warning('settings', 'Einstellungen unlesbar, Standardwerte', e);
      return const AppSettings();
    }
  }

  /// Saves [s] (via a temporary file, so a crash cannot leave half a file).
  Future<void> save(AppSettings s) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(s.toJson()), flush: true);
    await tmp.rename(file.path);
  }
}

/// The settings store; overridden in `main` with the app's documents
/// folder and in tests with one in memory.
final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => throw UnimplementedError('settingsStoreProvider not overridden'),
);

/// The settings read before the app started; overridden in `main`.
final initialSettingsProvider = Provider<AppSettings>(
  (ref) => const AppSettings(),
);

/// Holds the settings and saves them after every change.
class SettingsController extends Notifier<AppSettings> {
  Future<void> _saving = Future.value();

  @override
  AppSettings build() => ref.read(initialSettingsProvider);

  /// Turns the announcements on or off.
  void setSpeech(bool on) => _set(state.copyWith(speech: on));

  /// Chooses the input new matches start with.
  void setCameraInput(bool on) => _set(state.copyWith(cameraInput: on));

  /// Changes the thresholds of the image processing.
  void setVision(VisionConfig config) => _set(state.copyWith(vision: config));

  void _set(AppSettings s) {
    state = s;
    final store = ref.read(settingsStoreProvider);
    // One after the other: a slider changes the value many times.
    _saving = _saving.then((_) async {
      if (!identical(s, state)) return;
      try {
        await store.save(s);
      } on Object catch (e) {
        appLog.warning('settings', 'Einstellungen nicht gespeichert', e);
      }
    });
    unawaited(_saving);
  }
}

/// The settings.
final settingsProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);
