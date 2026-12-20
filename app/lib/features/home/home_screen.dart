import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../router.dart';

/// Start screen.
class HomeScreen extends StatelessWidget {
  /// Creates the start screen.
  const HomeScreen({super.key});

  /// App version shown in the footer; kept in sync with pubspec.yaml.
  static const appVersion = '0.1.0';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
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
                Card(
                  child: ListTile(
                    enabled: false,
                    leading: const Icon(Icons.sports_score),
                    title: Text(l10n.homeNewGame),
                    subtitle: Text(l10n.homeNewGameComingSoon),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.touch_app),
                    title: Text(l10n.homeBoardTest),
                    subtitle: Text(l10n.homeBoardTestSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(Routes.boardTest),
                  ),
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
