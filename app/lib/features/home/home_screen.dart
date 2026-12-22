import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_info.dart';
import '../../data/match_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../router.dart';
import '../game/format.dart';
import '../game/game_controller.dart';

/// Start screen.
class HomeScreen extends ConsumerWidget {
  /// Creates the start screen.
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final matches = ref.watch(storedMatchesProvider).value ?? const [];
    final unfinished = matches
        .where((m) => !m.match.isFinished && m.match.events.isNotEmpty)
        .firstOrNull;

    Widget entry({
      required Key key,
      required IconData icon,
      required String title,
      required String subtitle,
      required VoidCallback onTap,
    }) => Card(
      child: ListTile(
        key: key,
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                Icon(Icons.adjust, size: 72, color: theme.colorScheme.primary),
                const SizedBox(height: 12),
                Text(
                  l10n.appTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displaySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.homeTagline,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 32),
                if (unfinished != null)
                  entry(
                    key: const Key('homeResume'),
                    icon: Icons.play_circle,
                    title: l10n.homeResume,
                    subtitle: l10n.homeResumeSubtitle(
                      unfinished.match.settings.players.join(', '),
                      unfinished.match.settings.startScore,
                      formatDateTime(unfinished.createdAt),
                    ),
                    onTap: () {
                      ref
                          .read(gameControllerProvider.notifier)
                          .resume(unfinished);
                      context.push(Routes.game);
                    },
                  ),
                entry(
                  key: const Key('homeNewGame'),
                  icon: Icons.sports_score,
                  title: l10n.homeNewGame,
                  subtitle: l10n.homeNewGameSubtitle,
                  onTap: () => context.push(Routes.setup),
                ),
                entry(
                  key: const Key('homeStats'),
                  icon: Icons.insights,
                  title: l10n.homeStats,
                  subtitle: l10n.homeStatsSubtitle,
                  onTap: () => context.push(Routes.stats),
                ),
                entry(
                  key: const Key('homeCamera'),
                  icon: Icons.photo_camera,
                  title: l10n.homeCamera,
                  subtitle: l10n.homeCameraSubtitle,
                  onTap: () => context.push(Routes.cameraSetup),
                ),
                entry(
                  key: const Key('homeRecordings'),
                  icon: Icons.photo_library,
                  title: l10n.homeRecordings,
                  subtitle: l10n.homeRecordingsSubtitle,
                  onTap: () => context.push(Routes.recordings),
                ),
                entry(
                  key: const Key('homeBoardTest'),
                  icon: Icons.touch_app,
                  title: l10n.homeBoardTest,
                  subtitle: l10n.homeBoardTestSubtitle,
                  onTap: () => context.push(Routes.boardTest),
                ),
                entry(
                  key: const Key('homeSettings'),
                  icon: Icons.settings,
                  title: l10n.homeSettings,
                  subtitle: l10n.homeSettingsSubtitle,
                  onTap: () => context.push(Routes.settings),
                ),
                const SizedBox(height: 24),
                Text(
                  l10n.versionLabel(appVersion),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
