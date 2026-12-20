import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/match_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final docs = await getApplicationDocumentsDirectory();
  final repository = MatchRepository(Directory('${docs.path}/matches'));
  runApp(
    ProviderScope(
      overrides: [matchRepositoryProvider.overrideWithValue(repository)],
      child: const DartVisionApp(),
    ),
  );
}
