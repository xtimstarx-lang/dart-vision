import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// Hands files to the system share dialog. Only ever called after the user
/// pressed a button: nothing leaves the phone on its own.
abstract class ShareService {
  /// Shares the files at [paths].
  Future<void> shareFiles(List<String> paths, {String? subject});
}

/// [ShareService] backed by `share_plus`.
class PluginShareService implements ShareService {
  @override
  Future<void> shareFiles(List<String> paths, {String? subject}) async {
    await SharePlus.instance.share(
      ShareParams(files: [for (final p in paths) XFile(p)], subject: subject),
    );
  }
}

/// The share service; tests replace it with a recorder.
final shareServiceProvider = Provider<ShareService>(
  (ref) => PluginShareService(),
);
