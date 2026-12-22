import 'dart:ui' as ui;

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../platform/screen_wake.dart';
import '../../router.dart';
import '../../widgets/dartboard_painter.dart';
import '../camera/camera_session.dart';
import '../camera/camera_view.dart';
import 'calibration_controller.dart';
import 'calibration_editor.dart';
import 'calibration_painter.dart';
import 'frame_painting.dart';

/// Calibration (screen 4): the picture is frozen, the user taps K1–K4 on
/// the outer edge of the double ring (and optionally the bull), with a
/// magnifier and movable points; the wire model shows the result.
class CalibrationScreen extends StatelessWidget {
  /// Creates the screen.
  const CalibrationScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const UsesCamera(child: KeepScreenOn(child: _CalibrationBody()));
}

class _CalibrationBody extends ConsumerStatefulWidget {
  const _CalibrationBody();

  @override
  ConsumerState<_CalibrationBody> createState() => _CalibrationBodyState();
}

class _CalibrationBodyState extends ConsumerState<_CalibrationBody> {
  CalibrationEditor? _editor;

  /// The frozen picture: small parts of it are stored with the calibration
  /// to notice later that the phone was moved.
  GrayFrame? _frame;
  DisplayRotation? _rotation;
  ui.Image? _image;
  bool _capturing = false;
  bool _saving = false;

  /// Finger position while a point is dragged (widget pixels).
  Offset? _touch;
  int? _dragging;

  /// Whether the selected point is shown magnified in a corner (after it
  /// was tapped or nudged).
  bool _zoom = false;

  /// How close (logical pixels) a touch must be to grab a point.
  static const _hitRadius = 32.0;
  static const _magnifierSize = 120.0;
  static const _magnification = 3.0;

  @override
  void initState() {
    super.initState();
    // Until the new calibration is confirmed, the old one no longer applies:
    // exposure and focus follow the light again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(calibrationProvider.notifier).clear();
    });
    ref.listenManual(cameraSessionProvider, (_, next) {
      if (next.status == CameraStatus.running && _editor == null) {
        _freeze();
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  /// Takes the next camera frame as the picture to tap on. Points are kept
  /// when the frame size stays the same (the phone must not have moved).
  Future<void> _freeze() async {
    if (_capturing) return;
    _capturing = true;
    final session = ref.read(cameraSessionProvider.notifier);
    try {
      final frame = await session.captureFrame();
      final rotation = session.displayRotation;
      if (!mounted || rotation == null) return;
      final old = _editor;
      setState(() {
        if (old == null ||
            old.imageWidth != frame.width ||
            old.imageHeight != frame.height) {
          _editor = CalibrationEditor(
            imageWidth: frame.width,
            imageHeight: frame.height,
          );
        }
        _rotation = rotation;
        _frame = frame;
      });
      appLog.info(
        'calibration',
        'Bild eingefroren: ${frame.width}x${frame.height}, '
            'Drehung ${rotation.quarterTurns * 90}°',
      );
      final image = await grayFrameToImage(frame);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _image?.dispose();
        _image = image;
      });
    } on StateError catch (e) {
      // The camera stopped (e.g. app in the background); the listener tries
      // again once it runs.
      appLog.info('calibration', 'Bild nicht eingefroren: $e');
    } finally {
      _capturing = false;
    }
  }

  void _tap(CalibrationEditor editor, FrameMapping m, Offset o) {
    final p = m.toSensor(o);
    final hit = editor.nearest(p, _hitRadius / m.scaleX);
    setState(() {
      if (hit != null) {
        editor.selected = hit;
        _zoom = true;
      } else if (editor.canAdd) {
        editor.add(p);
        _zoom = false;
      }
    });
  }

  void _dragStart(CalibrationEditor editor, FrameMapping m, Offset o) {
    final p = m.toSensor(o);
    var i = editor.nearest(p, _hitRadius / m.scaleX);
    if (i == null) {
      if (!editor.canAdd) return;
      i = editor.add(p);
    }
    setState(() {
      editor.selected = i;
      _dragging = i;
      _touch = o;
      _zoom = false;
    });
  }

  void _dragUpdate(
    CalibrationEditor editor,
    FrameMapping m,
    Offset o,
    Offset delta,
  ) {
    final i = _dragging;
    if (i == null) return;
    final current = m.toWidget(editor.points[i]);
    setState(() {
      editor.move(i, m.toSensor(current + delta));
      _touch = o;
    });
  }

  void _dragEnd() {
    if (_dragging == null) return;
    setState(() {
      _dragging = null;
      _touch = null;
    });
  }

  /// Moves the selected point by one frame pixel in screen direction.
  void _nudge(
    CalibrationEditor editor,
    DisplayRotation r,
    double dx,
    double dy,
  ) {
    final i = editor.selected;
    if (i == null) return;
    final d = r.toDisplay(editor.points[i]);
    setState(() {
      editor.move(i, r.toSensor(ImagePoint(d.x + dx, d.y + dy)));
      _zoom = true;
    });
  }

  Future<void> _confirm(Calibration c) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    final frame = _frame;
    try {
      await ref
          .read(calibrationProvider.notifier)
          .confirm(frame == null ? c : c.withAnchors(frame));
      messenger.showSnackBar(SnackBar(content: Text(l10n.calibrationSaved)));
    } on Object catch (e) {
      appLog.error('calibration', 'Kalibrierung nicht gespeichert', e);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.calibrationSaveFailed('$e'))),
      );
    }
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.cameraSetup);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(cameraSessionProvider).status;
    final editor = _editor;
    final rotation = _rotation;

    final Widget body;
    if (editor == null || rotation == null) {
      body = Center(
        child: status == CameraStatus.running
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(l10n.calibrationFreezing),
                ],
              )
            : const SingleChildScrollView(child: CameraView()),
      );
    } else {
      body = _editorBody(context, editor, rotation);
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.calibrationTitle)),
      body: SafeArea(child: body),
    );
  }

  Widget _editorBody(
    BuildContext context,
    CalibrationEditor editor,
    DisplayRotation rotation,
  ) {
    final l10n = AppLocalizations.of(context);
    final calibration = editor.calibration;
    final selected = editor.selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: _instructions(context, editor),
        ),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: rotation.displayWidth / rotation.displayHeight,
              child: LayoutBuilder(
                builder: (context, c) => _picture(
                  context,
                  editor,
                  FrameMapping(rotation, c.biggest),
                ),
              ),
            ),
          ),
        ),
        _feedback(context, editor),
        if (selected != null)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  l10n.calibrationNudge(
                    calibrationPointLabel(selected, l10n.calibrationBullLabel),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                key: const Key('nudgeLeft'),
                tooltip: l10n.calibrationNudgeLeft,
                icon: const Icon(Icons.keyboard_arrow_left),
                onPressed: () => _nudge(editor, rotation, -1, 0),
              ),
              IconButton(
                key: const Key('nudgeUp'),
                tooltip: l10n.calibrationNudgeUp,
                icon: const Icon(Icons.keyboard_arrow_up),
                onPressed: () => _nudge(editor, rotation, 0, -1),
              ),
              IconButton(
                key: const Key('nudgeDown'),
                tooltip: l10n.calibrationNudgeDown,
                icon: const Icon(Icons.keyboard_arrow_down),
                onPressed: () => _nudge(editor, rotation, 0, 1),
              ),
              IconButton(
                key: const Key('nudgeRight'),
                tooltip: l10n.calibrationNudgeRight,
                icon: const Icon(Icons.keyboard_arrow_right),
                onPressed: () => _nudge(editor, rotation, 1, 0),
              ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 12, 8),
          child: Row(
            children: [
              IconButton(
                key: const Key('calibrationUndo'),
                tooltip: l10n.calibrationUndo,
                icon: const Icon(Icons.undo),
                onPressed: editor.points.isEmpty
                    ? null
                    : () => setState(() {
                        editor.removeLast();
                        _zoom = false;
                      }),
              ),
              IconButton(
                key: const Key('calibrationClear'),
                tooltip: l10n.calibrationClear,
                icon: const Icon(Icons.delete_sweep),
                onPressed: editor.points.isEmpty
                    ? null
                    : () => setState(() {
                        editor.clear();
                        _zoom = false;
                      }),
              ),
              IconButton(
                key: const Key('calibrationRefreeze'),
                tooltip: l10n.calibrationRefreeze,
                icon: const Icon(Icons.photo_camera),
                onPressed: _capturing ? null : _freeze,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('calibrationConfirm'),
                  icon: const Icon(Icons.check),
                  label: Text(l10n.calibrationConfirm),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: calibration == null || _saving
                      ? null
                      : () => _confirm(calibration),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _instructions(BuildContext context, CalibrationEditor editor) {
    final l10n = AppLocalizations.of(context);
    final next = editor.nextIndex;
    final valid = editor.calibration != null;
    final String text;
    if (next < CalibrationEditor.rimCount) {
      final (a, b) = CalibrationTargets.boundaries[next];
      text =
          '${l10n.calibrationTapPoint(next + 1, a, b)}\n'
          '${l10n.calibrationDragHint}';
    } else if (!valid) {
      text = l10n.calibrationFixPoints;
    } else if (next == CalibrationEditor.rimCount) {
      text = '${l10n.calibrationCheckWires}\n${l10n.calibrationTapBull}';
    } else {
      text = l10n.calibrationCheckWires;
    }
    // The diagram marks the selected point, otherwise the next one.
    final target = editor.selected ?? next;
    final marker = target < CalibrationEditor.rimCount
        ? CalibrationTargets.rimPoints()[target]
        : CalibrationTargets.bull;
    final label = target < CalibrationEditor.maxPoints
        ? calibrationPointLabel(target, l10n.calibrationBullLabel)
        : l10n.calibrationBullLabel;
    return Row(
      children: [
        Semantics(
          label: l10n.calibrationDiagram(label),
          child: SizedBox.square(
            dimension: 68,
            child: CustomPaint(
              key: const Key('calibrationDiagram'),
              painter: DartboardPainter(markers: [marker]),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            key: const Key('calibrationInstruction'),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }

  Widget _feedback(BuildContext context, CalibrationEditor editor) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final result = editor.result;
    final lines = <Widget>[];
    if (result != null) {
      for (final issue in result.issues) {
        lines.add(
          Text(
            switch (issue) {
              CalibrationIssue.tooFewPoints => l10n.calibrationIssueDegenerate,
              CalibrationIssue.collinear => l10n.calibrationIssueCollinear,
              CalibrationIssue.notClockwise => l10n.calibrationIssueOrder,
              CalibrationIssue.degenerate => l10n.calibrationIssueDegenerate,
              CalibrationIssue.boardOutsideImage =>
                l10n.calibrationIssueOutside,
            },
            key: Key('issue_${issue.name}'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        );
      }
      final c = result.calibration;
      final bull = c?.bullErrorMm;
      if (c != null && bull != null) {
        final mm = bull.toStringAsFixed(1).replaceAll('.', ',');
        lines.add(
          Text(
            c.hasBullWarning
                ? l10n.calibrationBullWarning(mm)
                : l10n.calibrationBullOk(mm),
            key: const Key('bullCheck'),
            style: TextStyle(
              color: c.hasBullWarning
                  ? theme.colorScheme.error
                  : theme.colorScheme.primary,
            ),
          ),
        );
      }
    }
    if (lines.isEmpty) return const SizedBox(height: 4);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: lines,
      ),
    );
  }

  Widget _picture(
    BuildContext context,
    CalibrationEditor editor,
    FrameMapping m,
  ) {
    final l10n = AppLocalizations.of(context);
    final calibration = editor.calibration;
    final selected = editor.selected;
    Widget? magnifier;
    final touch = _touch;
    final dragging = _dragging;
    if (touch != null && dragging != null) {
      // Above the finger (below it near the top edge), looking at the point.
      final above = touch.dy > _magnifierSize + 50;
      final center = touch.translate(0, above ? -100 : 100);
      magnifier = _magnifier(center, m.toWidget(editor.points[dragging]));
    } else if (_zoom && selected != null) {
      // In the corner opposite the point, so it does not cover it.
      final p = m.toWidget(editor.points[selected]);
      const half = _magnifierSize / 2 + 4;
      final center = Offset(
        p.dx < m.size.width / 2 ? m.size.width - half : half,
        p.dy < m.size.height / 2 ? m.size.height - half : half,
      );
      magnifier = _magnifier(center, p);
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Semantics(
            label: l10n.calibrationPictureSemantics,
            child: GestureDetector(
              key: const Key('calibrationImage'),
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onTapUp: (d) => _tap(editor, m, d.localPosition),
              onPanStart: (d) => _dragStart(editor, m, d.localPosition),
              onPanUpdate: (d) =>
                  _dragUpdate(editor, m, d.localPosition, d.delta),
              onPanEnd: (_) => _dragEnd(),
              onPanCancel: _dragEnd,
              child: CustomPaint(
                painter: CalibrationPainter(
                  rotation: m.rotation,
                  image: _image,
                  points: editor.points,
                  selected: selected,
                  wires: calibration == null ? null : WireModel.of(calibration),
                  bullLabel: l10n.calibrationBullLabel,
                ),
              ),
            ),
          ),
        ),
        ?magnifier,
      ],
    );
  }

  Widget _magnifier(Offset center, Offset focus) => Positioned(
    left: center.dx - _magnifierSize / 2,
    top: center.dy - _magnifierSize / 2,
    child: IgnorePointer(
      child: RawMagnifier(
        key: const Key('calibrationMagnifier'),
        size: const Size.square(_magnifierSize),
        magnificationScale: _magnification,
        focalPointOffset: focus - center,
        decoration: const MagnifierDecoration(
          shape: CircleBorder(
            side: BorderSide(color: CalibrationColors.selected, width: 2),
          ),
          shadows: [BoxShadow(blurRadius: 6)],
        ),
      ),
    ),
  );
}
