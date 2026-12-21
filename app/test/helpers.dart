import 'dart:convert';
import 'dart:io';

import 'package:dartvision_app/app.dart';
import 'package:dartvision_app/data/match_repository.dart';
import 'package:dartvision_app/features/camera/camera_session.dart';
import 'package:dartvision_app/platform/frame_processor.dart';
import 'package:dartvision_app/platform/screen_wake.dart';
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

/// The app wired to [repo] and, optionally, a fake [camera]. Frames are
/// processed synchronously and the screen wake lock does nothing.
Widget testApp(MatchRepository repo, {FakeCameraService? camera}) =>
    ProviderScope(
      overrides: [
        matchRepositoryProvider.overrideWithValue(repo),
        cameraServiceProvider.overrideWithValue(camera ?? FakeCameraService()),
        frameProcessorFactoryProvider.overrideWithValue(
          (config) async => InlineFrameProcessor(config),
        ),
        screenWakeProvider.overrideWithValue(ScreenWake((_) async {})),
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
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .last,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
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
