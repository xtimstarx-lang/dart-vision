import 'dart:async';
import 'dart:ui' as ui;

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../calibration/calibration_controller.dart';
import '../calibration/frame_painting.dart';
import '../camera/camera_session.dart';
import '../game/detection_painter.dart';

/// Shows how the last dart was found: the analysed picture with the changed
/// pixels, every dart with axis, tip and expected direction, the wire
/// model, thresholds and the time of each step.
class DetectionDebug extends ConsumerStatefulWidget {
  /// Creates the section.
  const DetectionDebug({super.key});

  @override
  ConsumerState<DetectionDebug> createState() => _DetectionDebugState();
}

class _DetectionDebugState extends ConsumerState<DetectionDebug> {
  late final CameraSession _camera = ref.read(cameraSessionProvider.notifier);
  StreamSubscription<PipelineResult>? _results;
  bool _startedHere = false;
  bool _showMask = true;
  TurnPhase? _phase;
  DetectionSnapshot? _snapshot;
  int? _latencyMicros;
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _camera.setKeepSnapshots(true);
    _results = _camera.results.listen(_onResult);
  }

  @override
  void dispose() {
    unawaited(_results?.cancel());
    _camera.setKeepSnapshots(false);
    if (_startedHere) _camera.stopDetection();
    _image?.dispose();
    super.dispose();
  }

  void _onResult(PipelineResult r) {
    final snapshot = r.snapshot;
    if (r.phase == _phase && snapshot == null) return;
    setState(() {
      _phase = r.phase;
      if (snapshot == null) return;
      _snapshot = snapshot;
      _latencyMicros = r.events
          .whereType<DartsFound>()
          .firstOrNull
          ?.latencyMicros;
    });
    if (snapshot != null) unawaited(_draw());
  }

  Future<void> _draw() async {
    final s = _snapshot;
    if (s == null) return;
    final image = await grayFrameToImage(
      s.picture,
      mask: _showMask ? s.analysis.image.mask : null,
      tint: DetectionColors.changed,
    );
    if (!mounted || !identical(s, _snapshot)) {
      image.dispose();
      return;
    }
    setState(() {
      _image?.dispose();
      _image = image;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final calibration = ref.watch(calibrationProvider);
    final rotation = _camera.displayRotation;
    final snapshot = _snapshot;
    final image = _image;

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value, style: theme.textTheme.titleSmall),
        ],
      ),
    );
    String ms(int micros) => (micros / 1000).toStringAsFixed(0);

    final List<Widget> content;
    if (calibration == null) {
      content = [Text(l10n.debugDetectionNeedsCalibration)];
    } else if (!_camera.isDetecting) {
      content = [
        FilledButton.tonal(
          key: const Key('debugStartDetection'),
          onPressed: () => setState(() {
            _camera.startDetection();
            _startedHere = true;
          }),
          child: Text(l10n.debugDetectionStart),
        ),
      ];
    } else {
      content = [
        row(l10n.debugPhase, _phase?.name ?? '–'),
        if (snapshot == null) Text(l10n.debugDetectionWaiting),
        if (snapshot != null) ...[
          if (image != null && rotation != null)
            _picture(calibration, rotation, snapshot, image),
          CheckboxListTile(
            key: const Key('debugMask'),
            contentPadding: EdgeInsets.zero,
            value: _showMask,
            title: Text(l10n.debugMask),
            subtitle: Text(l10n.debugLegend),
            onChanged: (v) {
              setState(() => _showMask = v ?? true);
              unawaited(_draw());
            },
          ),
          for (final d in snapshot.analysis.darts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.debugDart(
                      d.field.label,
                      (d.confidence * 100).round(),
                      d.lengthMm.round(),
                      d.tiltDegrees.round(),
                    ),
                    style: theme.textTheme.titleSmall,
                  ),
                  if (d.doubts.isNotEmpty)
                    Text(
                      l10n.debugDartDoubts(
                        d.doubts.map((x) => x.name).join(', '),
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          row(l10n.debugKind, snapshot.analysis.kind.name),
          row(
            l10n.debugChangeThresholds,
            '${snapshot.analysis.image.low} / ${snapshot.analysis.image.high}'
            ' / ${snapshot.analysis.image.sigma.toStringAsFixed(1)}',
          ),
          row(
            l10n.debugBrightness,
            '${snapshot.analysis.image.gain.toStringAsFixed(2)} / '
            '${snapshot.analysis.image.offset.toStringAsFixed(1)}',
          ),
          row(
            l10n.debugChanged,
            '${(snapshot.analysis.image.changedFraction * 100).toStringAsFixed(1)}'
            ' % / ${snapshot.analysis.image.blobs.length}',
          ),
          row(
            l10n.debugTimes,
            '${ms(snapshot.analysis.differenceMicros)} / '
            '${ms(snapshot.analysis.searchMicros)} ms',
          ),
          if (_latencyMicros != null)
            row(l10n.debugLatency, '${ms(_latencyMicros!)} ms'),
        ],
      ];
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.debugDetection, style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        ...content,
      ],
    );
  }

  Widget _picture(
    Calibration calibration,
    DisplayRotation rotation,
    DetectionSnapshot snapshot,
    ui.Image image,
  ) {
    final crop = BoardView(
      calibration,
      hFovDegrees: _camera.config.hFovDegrees,
    ).crop;
    final part = FrameMapping.displayRect(rotation, crop);
    return AspectRatio(
      aspectRatio: part.width / part.height,
      child: ClipRect(
        child: CustomPaint(
          key: const Key('debugPicture'),
          painter: _SnapshotPainter(
            image: image,
            crop: crop,
            part: part,
            rotation: rotation,
            wires: WireModel.of(calibration),
            darts: snapshot.analysis.darts,
            minConfidence: _camera.config.minConfidence,
            wireColor: Theme.of(context).colorScheme.secondary,
          ),
        ),
      ),
    );
  }
}

class _SnapshotPainter extends CustomPainter {
  _SnapshotPainter({
    required this.image,
    required this.crop,
    required this.part,
    required this.rotation,
    required this.wires,
    required this.darts,
    required this.minConfidence,
    required this.wireColor,
  });

  final ui.Image image;
  final CropRect crop;
  final Rect part;
  final DisplayRotation rotation;
  final WireModel wires;
  final List<DetectedDart> darts;
  final double minConfidence;
  final Color wireColor;

  @override
  void paint(Canvas canvas, Size size) {
    final m = FrameMapping.part(rotation, size, part);
    paintFrame(
      canvas,
      m,
      image,
      at: Offset(crop.x.toDouble(), crop.y.toDouble()),
    );
    paintWires(canvas, m, wires, wireColor.withValues(alpha: 0.6));
    for (final d in darts) {
      paintDart(
        canvas,
        m,
        d,
        minConfidence: minConfidence,
        length: 120,
        expected: true,
      );
    }
  }

  @override
  bool shouldRepaint(_SnapshotPainter old) =>
      old.image != image ||
      old.darts != darts ||
      old.rotation != rotation ||
      old.minConfidence != minConfidence;
}
