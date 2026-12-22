import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// How to set up the phone next to the board (same content as
/// docs/SETUP_GUIDE.md).
class SetupGuideScreen extends StatelessWidget {
  /// Creates the screen.
  const SetupGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final sections = [
      (l10n.guidePlaceTitle, l10n.guidePlaceText),
      (l10n.guideAngleTitle, l10n.guideAngleText),
      (l10n.guideFrameTitle, l10n.guideFrameText),
      (l10n.guideFixTitle, l10n.guideFixText),
      (l10n.guideLightTitle, l10n.guideLightText),
      (l10n.guidePowerTitle, l10n.guidePowerText),
      (l10n.guideCalibrationTitle, l10n.guideCalibrationText),
      (l10n.guidePlayTitle, l10n.guidePlayText),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(l10n.guideTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(l10n.guideIntro, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Text(
                    l10n.guideSketch,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      height: 1.2,
                    ),
                  ),
                ),
              ),
            ),
            for (final (title, text) in sections) ...[
              const SizedBox(height: 16),
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(text),
            ],
          ],
        ),
      ),
    );
  }
}
