import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_info.dart';
import '../../data/settings_store.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/speech_service.dart';

/// Settings (screen 9): announcements, detection, privacy and licences.
class SettingsScreen extends ConsumerWidget {
  /// Creates the screen.
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final vision = settings.vision;

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );

    Future<void> test() async {
      final messenger = ScaffoldMessenger.of(context);
      final ok = await ref.read(speechServiceProvider).speak(l10n.saySample);
      if (!ok) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.settingsSpeechMissing)),
        );
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            heading(l10n.settingsSpeech),
            SwitchListTile(
              key: const Key('speech'),
              title: Text(l10n.settingsSpeech),
              subtitle: Text(l10n.settingsSpeechSubtitle),
              value: settings.speech,
              onChanged: controller.setSpeech,
            ),
            ListTile(
              key: const Key('testSpeech'),
              leading: const Icon(Icons.volume_up),
              title: Text(l10n.settingsSpeechTest),
              onTap: test,
            ),
            heading(l10n.settingsDetection),
            _SliderTile(
              id: 'confidence',
              label: l10n.settingsConfidence(
                (vision.minConfidence * 100).round(),
              ),
              hint: l10n.settingsConfidenceHint,
              value: vision.minConfidence,
              min: 0.5,
              max: 0.95,
              divisions: 9,
              onChanged: (v) =>
                  controller.setVision(vision.copyWith(minConfidence: v)),
            ),
            ExpansionTile(
              key: const Key('advanced'),
              title: Text(l10n.settingsAdvanced),
              children: [
                _SliderTile(
                  id: 'fov',
                  label: l10n.settingsFov(vision.hFovDegrees.round()),
                  hint: l10n.settingsFovHint,
                  value: vision.hFovDegrees,
                  min: 50,
                  max: 90,
                  divisions: 40,
                  onChanged: (v) =>
                      controller.setVision(vision.copyWith(hFovDegrees: v)),
                ),
                _SliderTile(
                  id: 'change',
                  label: l10n.settingsChange(vision.minChangeThreshold),
                  hint: l10n.settingsChangeHint,
                  value: vision.minChangeThreshold.toDouble(),
                  min: 3,
                  max: 25,
                  divisions: 22,
                  onChanged: (v) => controller.setVision(
                    vision.copyWith(minChangeThreshold: v.round()),
                  ),
                ),
                _SliderTile(
                  id: 'noise',
                  label: l10n.settingsNoise(_decimal(vision.changeNoiseFactor)),
                  value: vision.changeNoiseFactor,
                  min: 3,
                  max: 10,
                  divisions: 14,
                  onChanged: (v) => controller.setVision(
                    vision.copyWith(changeNoiseFactor: v),
                  ),
                ),
                _SliderTile(
                  id: 'shift',
                  label: l10n.settingsShift(_decimal(vision.maxCameraShiftPx)),
                  value: vision.maxCameraShiftPx,
                  min: 1,
                  max: 6,
                  divisions: 10,
                  onChanged: (v) => controller.setVision(
                    vision.copyWith(maxCameraShiftPx: v),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: TextButton(
                      key: const Key('resetDetection'),
                      onPressed: () =>
                          controller.setVision(const VisionConfig()),
                      child: Text(l10n.settingsReset),
                    ),
                  ),
                ),
              ],
            ),
            heading(l10n.settingsAbout),
            ListTile(
              title: Text(l10n.settingsPrivacy),
              subtitle: Text(l10n.settingsPrivacyText),
            ),
            ListTile(
              key: const Key('licenses'),
              title: Text(l10n.settingsLicenses),
              subtitle: Text(l10n.versionLabel(appVersion)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(
                context: context,
                applicationName: l10n.appTitle,
                applicationVersion: appVersion,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _decimal(double v) => v.toStringAsFixed(1).replaceAll('.', ',');
}

class _SliderTile extends StatelessWidget {
  const _SliderTile({
    required this.id,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
    this.hint,
  });

  final String id;
  final String label;
  final String? hint;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, key: Key('${id}Label')),
        Slider(
          key: Key(id),
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          semanticFormatterCallback: (_) => label,
          onChanged: onChanged,
        ),
        if (hint != null)
          Text(hint!, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}
