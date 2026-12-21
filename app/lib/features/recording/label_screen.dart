import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/recording_store.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/field_names.dart';
import '../../widgets/field_picker_sheet.dart';
import '../calibration/calibration_painter.dart';
import '../calibration/frame_painting.dart';
import 'label_draft.dart';

/// Label mode (spec M5): the picture after the throw (or before, to
/// compare), the user taps the exact tip of every new dart with a
/// magnifier, the field follows from the calibration and can be corrected.
/// "Pulled" and "nothing new" mark captures without new darts.
class LabelScreen extends ConsumerStatefulWidget {
  /// Creates the screen for capture [captureId] of session [sessionId].
  const LabelScreen({
    super.key,
    required this.sessionId,
    required this.captureId,
  });

  /// Session id.
  final String sessionId;

  /// Capture to start with.
  final int captureId;

  @override
  ConsumerState<LabelScreen> createState() => _LabelScreenState();
}

class _LabelScreenState extends ConsumerState<LabelScreen> {
  RecordingSession? _session;
  LabelDraft? _draft;
  bool _missing = false;
  bool _saving = false;
  bool _showBefore = false;
  ui.Image? _after;
  ui.Image? _before;
  WireModel? _wires;
  int _loads = 0;

  /// Selected dart (for the magnifier and nudging).
  int? _selected;

  /// Finger position while a tip is dragged (widget pixels).
  Offset? _touch;
  int? _dragging;

  static const _hitRadius = 32.0;
  static const _magnifierSize = 120.0;
  static const _magnification = 3.0;

  RecordingStore get _store => ref.read(recordingStoreProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_open(widget.captureId));
  }

  @override
  void dispose() {
    _after?.dispose();
    _before?.dispose();
    super.dispose();
  }

  Future<void> _open(int captureId) async {
    final session = _session ?? await _store.load(widget.sessionId);
    final capture = session?.byId(captureId);
    if (!mounted) return;
    if (session == null || capture == null) {
      setState(() => _missing = true);
      return;
    }
    final load = ++_loads;
    setState(() {
      _session = session;
      _draft = LabelDraft(capture, session.meta.calibration);
      _wires = shiftWires(
        WireModel.of(session.meta.calibration),
        -capture.crop.x.toDouble(),
        -capture.crop.y.toDouble(),
      );
      _selected = null;
      _showBefore = false;
      _after?.dispose();
      _before?.dispose();
      _after = null;
      _before = null;
    });
    final after = await _decode(capture.frameAfter);
    if (!mounted || load != _loads) {
      after?.dispose();
      return;
    }
    setState(() => _after = after);
    final before = await _decode(capture.frameBefore);
    if (!mounted || load != _loads) {
      before?.dispose();
      return;
    }
    setState(() => _before = before);
  }

  Future<ui.Image?> _decode(String path) async {
    final Uint8List? bytes;
    try {
      bytes = await _store.readFile(widget.sessionId, path);
    } on Object catch (e) {
      appLog.warning('label', 'Bild $path nicht lesbar', e);
      return null;
    }
    if (bytes == null) return null;
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      return image;
    } on Object catch (e) {
      appLog.warning('label', 'Bild $path nicht dekodierbar', e);
      return null;
    }
  }

  /// Saves [label] for the current capture and moves on to the next one
  /// without a label (or back to the session when all are done).
  Future<void> _save(CaptureLabel label) async {
    final session = _session;
    final draft = _draft;
    if (session == null || draft == null || _saving) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    final id = draft.capture.id;
    session.replace(draft.capture.withLabel(label));
    try {
      await _store.save(session);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    ref
      ..invalidate(recordingSessionProvider(widget.sessionId))
      ..invalidate(recordingSessionsProvider);
    if (!mounted) return;
    final summary = labelSummary(
      label,
      removal: l10n.captureRemoval,
      nothing: l10n.captureNothing,
    )!;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '${l10n.captureTitle(id)} · ${l10n.labelSaved(summary)}',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    final open = session.captures.where((c) => c.label == null).toList();
    final next = open.where((c) => c.id > id).firstOrNull ?? open.firstOrNull;
    if (next == null) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.labelDone)));
      context.pop();
    } else {
      await _open(next.id);
    }
  }

  Future<void> _correct(int i) async {
    final draft = _draft!;
    final l10n = AppLocalizations.of(context);
    final field = await showFieldPicker(
      context,
      title: l10n.labelCorrectField(i + 1),
      current: draft.darts[i].field,
    );
    if (field != null && mounted) setState(() => draft.setField(i, field));
  }

  /// Crop-local sensor pixel → full-frame pixel and back.
  static ImagePoint _toFrame(CropRect c, ImagePoint p) =>
      ImagePoint(p.x + c.x, p.y + c.y);
  static ImagePoint _toCrop(CropRect c, ImagePoint p) =>
      ImagePoint(p.x - c.x, p.y - c.y);

  /// The dart whose tip lies within the hit radius of [o], if any.
  int? _hit(LabelDraft draft, FrameMapping m, Offset o) {
    int? best;
    var bestD = _hitRadius;
    for (final (i, d) in draft.darts.indexed) {
      final tip = d.tip;
      if (tip == null) continue;
      final dist = (m.toWidget(_toCrop(draft.capture.crop, tip)) - o).distance;
      if (dist <= bestD) {
        best = i;
        bestD = dist;
      }
    }
    return best;
  }

  void _tap(LabelDraft draft, FrameMapping m, Offset o) {
    final hit = _hit(draft, m, o);
    setState(() {
      if (hit != null) {
        _selected = hit;
      } else if (draft.canAdd) {
        draft.addTip(_toFrame(draft.capture.crop, m.toSensor(o)));
        _selected = draft.darts.length - 1;
      }
    });
  }

  void _dragStart(LabelDraft draft, FrameMapping m, Offset o) {
    final hit = _hit(draft, m, o);
    if (hit == null) return;
    setState(() {
      _dragging = hit;
      _selected = hit;
      _touch = o;
    });
  }

  void _dragUpdate(LabelDraft draft, FrameMapping m, Offset o, Offset delta) {
    final i = _dragging;
    if (i == null) return;
    final tip = draft.darts[i].tip!;
    // Moves by the finger's delta so the tip does not jump under it.
    final w = m.toWidget(_toCrop(draft.capture.crop, tip)) + delta;
    setState(() {
      draft.moveTip(i, _toFrame(draft.capture.crop, m.toSensor(w)));
      _touch = o;
    });
  }

  void _dragEnd() => setState(() {
    _dragging = null;
    _touch = null;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final draft = _draft;
    final session = _session;
    if (_missing || draft == null || session == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.sessionsTitle)),
        body: Center(
          child: _missing
              ? Text(l10n.labelNotFound)
              : const CircularProgressIndicator(),
        ),
      );
    }
    final crop = draft.capture.crop;
    final rotation = DisplayRotation(
      session.meta.displayQuarterTurns,
      crop.width,
      crop.height,
    );
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.labelTitle(draft.capture.id))),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Text(
                draft.canAdd ? l10n.labelHint : l10n.labelFull,
                key: const Key('labelHint'),
              ),
            ),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: rotation.displayWidth / rotation.displayHeight,
                  child: LayoutBuilder(
                    builder: (context, c) => _picture(
                      context,
                      draft,
                      FrameMapping(rotation, c.biggest),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  SegmentedButton<bool>(
                    key: const Key('labelPictureToggle'),
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: false, label: Text(l10n.labelAfter)),
                      ButtonSegment(value: true, label: Text(l10n.labelBefore)),
                    ],
                    selected: {_showBefore},
                    onSelectionChanged: (s) =>
                        setState(() => _showBefore = s.first),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      children: [
                        for (final (i, d) in draft.darts.indexed)
                          ActionChip(
                            key: Key('labelDart$i'),
                            avatar: Icon(
                              d.fieldCorrected ? Icons.edit : Icons.place,
                              size: 18,
                              color: i == _selected
                                  ? theme.colorScheme.primary
                                  : null,
                            ),
                            tooltip: l10n.labelCorrectField(i + 1),
                            label: Text(
                              d.fieldCorrected
                                  ? l10n.labelDartCorrected(
                                      i + 1,
                                      d.field.label,
                                    )
                                  : l10n.labelDart(i + 1, d.field.label),
                              semanticsLabel: fieldName(l10n, d.field),
                            ),
                            onPressed: () => _correct(i),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _actions(context, draft),
          ],
        ),
      ),
    );
  }

  Widget _actions(BuildContext context, LabelDraft draft) {
    final l10n = AppLocalizations.of(context);
    final busy = _saving;
    Widget half(Widget child) => Expanded(child: child);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              half(
                OutlinedButton(
                  key: const Key('labelMiss'),
                  onPressed: draft.canAdd && !busy
                      ? () => setState(() {
                          draft.addMiss();
                          _selected = null;
                        })
                      : null,
                  child: Text(l10n.labelMiss),
                ),
              ),
              const SizedBox(width: 8),
              half(
                OutlinedButton(
                  key: const Key('labelUndo'),
                  onPressed: draft.darts.isNotEmpty && !busy
                      ? () => setState(() {
                          draft.removeLast();
                          _selected = null;
                        })
                      : null,
                  child: Text(l10n.labelUndo),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              half(
                OutlinedButton(
                  key: const Key('labelRemoval'),
                  onPressed: busy
                      ? null
                      : () => _save(const CaptureLabel(removal: true)),
                  child: Text(l10n.labelRemoval),
                ),
              ),
              const SizedBox(width: 8),
              half(
                OutlinedButton(
                  key: const Key('labelNothing'),
                  onPressed: busy ? null : () => _save(const CaptureLabel()),
                  child: Text(l10n.labelNothing),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FilledButton(
            key: const Key('labelSave'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: draft.darts.isNotEmpty && !busy
                ? () => _save(draft.dartsLabel)
                : null,
            child: Text(l10n.labelSave),
          ),
        ],
      ),
    );
  }

  Widget _picture(BuildContext context, LabelDraft draft, FrameMapping m) {
    final l10n = AppLocalizations.of(context);
    final crop = draft.capture.crop;
    Widget? magnifier;
    final touch = _touch;
    final dragging = _dragging;
    if (touch != null && dragging != null) {
      final tip = draft.darts[dragging].tip!;
      final above = touch.dy > _magnifierSize + 50;
      final center = touch.translate(0, above ? -100 : 100);
      magnifier = Positioned(
        left: center.dx - _magnifierSize / 2,
        top: center.dy - _magnifierSize / 2,
        child: IgnorePointer(
          child: RawMagnifier(
            key: const Key('labelMagnifier'),
            size: const Size.square(_magnifierSize),
            magnificationScale: _magnification,
            focalPointOffset: m.toWidget(_toCrop(crop, tip)) - center,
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
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Semantics(
            label: l10n.labelPictureSemantics,
            child: GestureDetector(
              key: const Key('labelImage'),
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onTapUp: (d) => _tap(draft, m, d.localPosition),
              onPanStart: (d) => _dragStart(draft, m, d.localPosition),
              onPanUpdate: (d) =>
                  _dragUpdate(draft, m, d.localPosition, d.delta),
              onPanEnd: (_) => _dragEnd(),
              onPanCancel: _dragEnd,
              child: CustomPaint(
                painter: LabelPainter(
                  rotation: m.rotation,
                  image: _showBefore ? _before : _after,
                  tips: [
                    for (final d in draft.darts)
                      d.tip == null ? null : _toCrop(crop, d.tip!),
                  ],
                  selected: _selected,
                  wires: _wires,
                  wireColor: Theme.of(context).colorScheme.secondary,
                ),
              ),
            ),
          ),
        ),
        ?magnifier,
      ],
    );
  }
}

/// [wires] moved by ([dx], [dy]) pixels, e.g. into a crop.
WireModel shiftWires(WireModel wires, double dx, double dy) {
  ImagePoint s(ImagePoint p) => ImagePoint(p.x + dx, p.y + dy);
  return WireModel(
    rings: [
      for (final r in wires.rings) [for (final p in r) s(p)],
    ],
    spokes: [for (final (a, b) in wires.spokes) (s(a), s(b))],
    labels: {
      for (final MapEntry(:key, :value) in wires.labels.entries) key: s(value),
    },
  );
}

/// Paints the picture of a capture with the faint wire model and the
/// labelled tips (numbered crosshairs).
class LabelPainter extends CustomPainter {
  /// Creates the painter; [tips] are crop pixels, `null` for darts
  /// without a tip (missed).
  LabelPainter({
    required this.rotation,
    required this.image,
    required this.tips,
    required this.selected,
    required this.wires,
    required this.wireColor,
  });

  /// Turn between crop and screen.
  final DisplayRotation rotation;

  /// The picture (crop, sensor orientation), `null` while loading.
  final ui.Image? image;

  /// Tips per dart.
  final List<ImagePoint?> tips;

  /// Highlighted dart.
  final int? selected;

  /// Wire model in crop pixels.
  final WireModel? wires;

  /// Colour of the wires.
  final Color wireColor;

  @override
  void paint(Canvas canvas, Size size) {
    final m = FrameMapping(rotation, size);
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black);
    final img = image;
    if (img != null) paintFrame(canvas, m, img);
    final w = wires;
    if (w != null) {
      paintWires(
        canvas,
        m,
        w,
        wireColor.withValues(alpha: 0.45),
        strokeWidth: 0.8,
      );
    }
    for (final (i, tip) in tips.indexed) {
      if (tip == null) continue;
      final o = m.toWidget(tip);
      final color = i == selected
          ? CalibrationColors.selected
          : CalibrationColors.point;
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas
        ..drawCircle(o, 9, paint)
        ..drawLine(o.translate(-14, 0), o.translate(-4, 0), paint)
        ..drawLine(o.translate(4, 0), o.translate(14, 0), paint)
        ..drawLine(o.translate(0, -14), o.translate(0, -4), paint)
        ..drawLine(o.translate(0, 4), o.translate(0, 14), paint);
      final tp = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, o.translate(10, -22));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(LabelPainter old) => true;
}
