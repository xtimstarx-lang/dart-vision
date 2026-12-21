import 'dart:io';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reads the phone model for the recording metadata, e.g. "Google Pixel 7".
Future<String> readDeviceModel() async {
  try {
    final info = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final a = await info.androidInfo;
      return '${a.manufacturer} ${a.model}';
    }
    if (Platform.isIOS) {
      final i = await info.iosInfo;
      return '${i.modelName} (${i.utsname.machine})';
    }
  } on Object catch (e) {
    appLog.warning('device', 'Gerätemodell nicht lesbar', e);
  }
  return Platform.operatingSystem;
}

/// Reads the phone model; tests return a fixed name.
final deviceModelProvider = Provider<Future<String> Function()>(
  (ref) => readDeviceModel,
);
