import 'package:go_router/go_router.dart';

import 'features/board_test/board_test_screen.dart';
import 'features/home/home_screen.dart';

/// Route paths.
abstract final class Routes {
  /// Start screen.
  static const home = '/';

  /// Virtual board test screen.
  static const boardTest = '/board-test';
}

/// Creates the app router.
GoRouter createRouter() => GoRouter(
  routes: [
    GoRoute(path: Routes.home, builder: (context, state) => const HomeScreen()),
    GoRoute(
      path: Routes.boardTest,
      builder: (context, state) => const BoardTestScreen(),
    ),
  ],
);
