import 'package:go_router/go_router.dart';

import 'features/board_test/board_test_screen.dart';
import 'features/calibration/calibration_screen.dart';
import 'features/camera/camera_setup_screen.dart';
import 'features/camera/setup_guide_screen.dart';
import 'features/debug/vision_debug_screen.dart';
import 'features/game/game_screen.dart';
import 'features/game/game_setup_screen.dart';
import 'features/game/summary_screen.dart';
import 'features/home/home_screen.dart';
import 'features/recording/evaluation_screen.dart';
import 'features/recording/label_screen.dart';
import 'features/recording/recording_screen.dart';
import 'features/recording/session_screen.dart';
import 'features/recording/sessions_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/stats/stats_screen.dart';

/// Route paths.
abstract final class Routes {
  /// Start screen.
  static const home = '/';

  /// New match settings.
  static const setup = '/setup';

  /// Running match.
  static const game = '/game';

  /// Finished match.
  static const summary = '/summary';

  /// Statistics over all matches.
  static const stats = '/stats';

  /// Settings.
  static const settings = '/settings';

  /// Virtual board test screen.
  static const boardTest = '/board-test';

  /// Camera setup assistant.
  static const cameraSetup = '/camera-setup';

  /// Calibration on a frozen picture.
  static const calibration = '/calibration';

  /// Setup guide text.
  static const setupGuide = '/setup-guide';

  /// Camera and vision figures.
  static const visionDebug = '/vision-debug';

  /// Recording mode.
  static const recording = '/recording';

  /// All recording sessions.
  static const recordings = '/recordings';

  /// Accuracy figures.
  static const evaluation = '/evaluation';

  /// One recording session.
  static String session(String id) => '$recordings/$id';

  /// Label mode for one capture of a session.
  static String label(String sessionId, int captureId) =>
      '$recordings/$sessionId/label/$captureId';
}

/// Creates the app router.
GoRouter createRouter() => GoRouter(
  routes: [
    GoRoute(path: Routes.home, builder: (context, state) => const HomeScreen()),
    GoRoute(
      path: Routes.setup,
      builder: (context, state) => const GameSetupScreen(),
    ),
    GoRoute(path: Routes.game, builder: (context, state) => const GameScreen()),
    GoRoute(
      path: Routes.summary,
      builder: (context, state) => const SummaryScreen(),
    ),
    GoRoute(
      path: Routes.stats,
      builder: (context, state) => const StatsScreen(),
    ),
    GoRoute(
      path: Routes.settings,
      builder: (context, state) => const SettingsScreen(),
    ),
    GoRoute(
      path: Routes.boardTest,
      builder: (context, state) => const BoardTestScreen(),
    ),
    GoRoute(
      path: Routes.cameraSetup,
      builder: (context, state) => const CameraSetupScreen(),
    ),
    GoRoute(
      path: Routes.calibration,
      builder: (context, state) => const CalibrationScreen(),
    ),
    GoRoute(
      path: Routes.setupGuide,
      builder: (context, state) => const SetupGuideScreen(),
    ),
    GoRoute(
      path: Routes.visionDebug,
      builder: (context, state) => const VisionDebugScreen(),
    ),
    GoRoute(
      path: Routes.recording,
      builder: (context, state) => const RecordingScreen(),
    ),
    GoRoute(
      path: Routes.recordings,
      builder: (context, state) => const SessionsScreen(),
    ),
    GoRoute(
      path: '${Routes.recordings}/:id',
      builder: (context, state) =>
          SessionScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '${Routes.recordings}/:id/label/:capture',
      builder: (context, state) => LabelScreen(
        sessionId: state.pathParameters['id']!,
        captureId: int.parse(state.pathParameters['capture']!),
      ),
    ),
    GoRoute(
      path: Routes.evaluation,
      builder: (context, state) => const EvaluationScreen(),
    ),
  ],
);
