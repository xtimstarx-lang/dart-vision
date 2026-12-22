import 'dart:async';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/settings_store.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/screen_wake.dart';
import '../camera/camera_session.dart';
import '../camera/camera_view.dart';
import 'detection_debug.dart';
import 'motion_chart.dart';

/// Debug screen: camera and processing figures, motion chart, the pictures
/// behind the last dart detection, thresholds and the log. Used to check
/// the targets on the phone (frame rate, processing time, memory over 10
/// minutes) and for figures in the thesis.
class VisionDebugScreen extends StatelessWidget {
  /// Creates the screen.
  const VisionDebugScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const UsesCamera(child: KeepScreenOn(child: _DebugBody()));
}

class _DebugBody extends ConsumerStatefulWidget {
  const _DebugBody();

  @override
  ConsumerState<_DebugBody> createState() => _DebugBodyState();
}

class _DebugBodyState extends ConsumerState<_DebugBody> {
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    _refresh = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  static String _ms(num micros) => (micros / 1000).toStringAsFixed(1);

  static String _duration(Duration d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.inHours}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(cameraSessionProvider);
    final session = ref.read(cameraSessionProvider.notifier);
    final stats = session.stats;
    final config = ref.watch(settingsProvider.select((s) => s.vision));
    final setVision = ref.read(settingsProvider.notifier).setVision;
    final last = stats.last;
    final info = state.handle?.info;
    final frame = session.frameSize;
    final rotation = session.displayRotation;
    final (rss, maxRss) = stats.memory;

    Widget row(String label, String value, {Key? key}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value, key: key, style: theme.textTheme.titleSmall),
        ],
      ),
    );

    final figures = <Widget>[
      if (info != null) ...[
        row(
          l10n.debugResolution,
          '${info.previewWidth} × ${info.previewHeight}',
        ),
        if (frame != null && rotation != null)
          row(
            l10n.debugFrame,
            '${frame.$1} × ${frame.$2} / ${rotation.quarterTurns * 90}°',
            key: const Key('debugFrame'),
          ),
        row(l10n.debugSensor, '${info.sensorOrientation}°'),
        row(
          l10n.debugExposure,
          session.exposureLocked ? l10n.debugLocked : l10n.debugAuto,
          key: const Key('debugExposure'),
        ),
      ],
      row(
        l10n.debugCameraFps,
        stats.cameraRate.perSecond.toStringAsFixed(1),
        key: const Key('debugCameraFps'),
      ),
      row(
        l10n.debugProcessedFps,
        stats.processedRate.perSecond.toStringAsFixed(1),
        key: const Key('debugProcessedFps'),
      ),
      row(l10n.debugDropped, '${stats.dropped}'),
      row(
        l10n.debugProcessing,
        '${_ms(stats.processing.mean)} / ${_ms(stats.processing.p95)} / '
        '${_ms(stats.processing.max)} ms',
      ),
      row(
        l10n.debugMotion,
        last == null
            ? '–'
            : '${(last.motion.motion * 100).toStringAsFixed(2)} %',
        key: const Key('debugMotion'),
      ),
      row(
        l10n.debugThreshold,
        last == null
            ? '–'
            : '${last.motion.threshold} / ${last.motion.noise} / '
                  '${last.motion.shift}',
      ),
      row(l10n.debugUptime, _duration(stats.uptime)),
      row(
        l10n.debugMemory,
        rss == 0 ? '–' : '${rss >> 20} / ${maxRss >> 20} MB',
      ),
    ];

    final logs = appLog.records.reversed.take(40).toList();

    return Scaffold(
      appBar: AppBar(title: Text(l10n.debugTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: const CameraView(),
              ),
            ),
            const SizedBox(height: 8),
            if (state.status == CameraStatus.running && last == null)
              Text(l10n.debugWaiting, textAlign: TextAlign.center),
            ...figures,
            const SizedBox(height: 8),
            MotionChart(
              samples: stats.history.toList(),
              limit: config.motionFraction,
            ),
            const SizedBox(height: 16),
            const DetectionDebug(),
            const SizedBox(height: 16),
            Text(l10n.debugSettings, style: theme.textTheme.titleMedium),
            Text(l10n.debugMinDiff(config.minDiffThreshold)),
            Slider(
              key: const Key('sliderMinDiff'),
              value: config.minDiffThreshold.toDouble(),
              min: 2,
              max: 40,
              divisions: 38,
              onChanged: (v) => setState(
                () => setVision(config.copyWith(minDiffThreshold: v.round())),
              ),
            ),
            Text(l10n.debugNoiseFactor(config.noiseFactor.toStringAsFixed(1))),
            Slider(
              value: config.noiseFactor,
              min: 2,
              max: 8,
              divisions: 12,
              onChanged: (v) =>
                  setState(() => setVision(config.copyWith(noiseFactor: v))),
            ),
            Text(
              l10n.debugMotionFraction(
                (config.motionFraction * 100).toStringAsFixed(2),
              ),
            ),
            Slider(
              value: config.motionFraction,
              min: 0.0005,
              max: 0.02,
              divisions: 39,
              onChanged: (v) =>
                  setState(() => setVision(config.copyWith(motionFraction: v))),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () =>
                    setState(() => setVision(const VisionConfig())),
                child: Text(l10n.debugReset),
              ),
            ),
            const SizedBox(height: 8),
            Text(l10n.debugLog, style: theme.textTheme.titleMedium),
            if (logs.isEmpty) Text(l10n.debugLogEmpty),
            for (final r in logs)
              Text(
                r.format(),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  color: r.level.index >= LogLevel.warning.index
                      ? theme.colorScheme.error
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
