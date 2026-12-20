import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:material_ui/material_ui.dart';

import 'board_canvas_mapping.dart';

/// Colours of a classic steel-tip dartboard.
class DartboardColors {
  /// Creates a colour set.
  const DartboardColors({
    this.dark = const Color(0xFF1C1C1C),
    this.light = const Color(0xFFF2E6CC),
    this.red = const Color(0xFFD0312D),
    this.green = const Color(0xFF1E8A43),
    this.numberRing = const Color(0xFF111111),
    this.numbers = const Color(0xFFF5F5F5),
    this.wire = const Color(0xFFB8B8B8),
    this.highlight = const Color(0xCCFFD54F),
    this.marker = const Color(0xFF29B6F6),
  });

  /// Single areas of the 20, 18, 13 … (even order index).
  final Color dark;

  /// Single areas of the 1, 4, 6 … (odd order index).
  final Color light;

  /// Double/triple of segments with a dark single area, and the bull.
  final Color red;

  /// Double/triple of segments with a light single area, and the outer bull.
  final Color green;

  /// Background of the number ring.
  final Color numberRing;

  /// Segment numbers.
  final Color numbers;

  /// Wires between fields.
  final Color wire;

  /// Overlay for highlighted fields.
  final Color highlight;

  /// Markers (e.g. detected dart tips).
  final Color marker;
}

/// Draws a dartboard from the core [BoardSpec], so the picture and the
/// scoring always use the same geometry.
class DartboardPainter extends CustomPainter {
  /// Creates a painter.
  DartboardPainter({
    this.spec = BoardSpec.standard,
    this.colors = const DartboardColors(),
    this.highlighted = const {},
    this.markers = const [],
    this.displayRadiusMm = BoardCanvasMapping.defaultDisplayRadius,
  });

  /// Board geometry.
  final BoardSpec spec;

  /// Colour set.
  final DartboardColors colors;

  /// Fields drawn with a highlight overlay.
  final Set<DartField> highlighted;

  /// Points (mm) drawn as markers, e.g. tapped or detected dart tips.
  final List<BoardPoint> markers;

  /// Largest radius shown, see [BoardCanvasMapping].
  final double displayRadiusMm;

  @override
  void paint(Canvas canvas, Size size) {
    final m = BoardCanvasMapping(size, displayRadiusMm: displayRadiusMm);
    final fill = Paint()..style = PaintingStyle.fill;

    // Number ring background.
    fill.color = colors.numberRing;
    canvas.drawCircle(m.center, displayRadiusMm * m.scale, fill);

    // Segments from the outside in.
    for (var i = 0; i < 20; i++) {
      final darkSegment = i.isEven;
      final single = darkSegment ? colors.dark : colors.light;
      final ring = darkSegment ? colors.red : colors.green;
      final start = i * BoardSpec.segmentAngle - BoardSpec.segmentAngle / 2;
      _sector(
        canvas,
        m,
        spec.doubleInnerRadius,
        spec.doubleOuterRadius,
        start,
        ring,
      );
      _sector(
        canvas,
        m,
        spec.tripleOuterRadius,
        spec.doubleInnerRadius,
        start,
        single,
      );
      _sector(
        canvas,
        m,
        spec.tripleInnerRadius,
        spec.tripleOuterRadius,
        start,
        ring,
      );
      _sector(
        canvas,
        m,
        spec.outerBullRadius,
        spec.tripleInnerRadius,
        start,
        single,
      );
    }
    fill.color = colors.green;
    canvas.drawCircle(m.center, spec.outerBullRadius * m.scale, fill);
    fill.color = colors.red;
    canvas.drawCircle(m.center, spec.innerBullRadius * m.scale, fill);

    for (final field in highlighted) {
      _highlight(canvas, m, field);
    }

    _wires(canvas, m);
    _numbers(canvas, m);
    _markers(canvas, m);
  }

  void _sector(
    Canvas canvas,
    BoardCanvasMapping m,
    double innerMm,
    double outerMm,
    double startDegrees,
    Color color,
  ) {
    const sweepDeg = BoardSpec.segmentAngle;
    final start = BoardCanvasMapping.canvasAngle(startDegrees);
    final sweep =
        BoardCanvasMapping.canvasAngle(sweepDeg) -
        BoardCanvasMapping.canvasAngle(0);
    final path = Path()
      ..arcTo(m.circleRect(outerMm), start, sweep, true)
      ..arcTo(m.circleRect(innerMm), start + sweep, -sweep, false)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _highlight(Canvas canvas, BoardCanvasMapping m, DartField field) {
    final c = colors.highlight;
    switch (field) {
      case BullField():
        canvas.drawCircle(
          m.center,
          spec.innerBullRadius * m.scale,
          Paint()..color = c,
        );
      case OuterBullField():
        final path = Path()
          ..fillType = PathFillType.evenOdd
          ..addOval(m.circleRect(spec.outerBullRadius))
          ..addOval(m.circleRect(spec.innerBullRadius));
        canvas.drawPath(path, Paint()..color = c);
      case SegmentField(:final orderIndex):
        final start =
            orderIndex * BoardSpec.segmentAngle - BoardSpec.segmentAngle / 2;
        switch (field) {
          case SingleField():
            _sector(
              canvas,
              m,
              spec.outerBullRadius,
              spec.tripleInnerRadius,
              start,
              c,
            );
            _sector(
              canvas,
              m,
              spec.tripleOuterRadius,
              spec.doubleInnerRadius,
              start,
              c,
            );
          case DoubleField():
            _sector(
              canvas,
              m,
              spec.doubleInnerRadius,
              spec.doubleOuterRadius,
              start,
              c,
            );
          case TripleField():
            _sector(
              canvas,
              m,
              spec.tripleInnerRadius,
              spec.tripleOuterRadius,
              start,
              c,
            );
        }
      case MissField():
        break;
    }
  }

  void _wires(Canvas canvas, BoardCanvasMapping m) {
    final wire = Paint()
      ..color = colors.wire
      ..style = PaintingStyle.stroke
      ..strokeWidth = (0.9 * m.scale).clamp(0.5, 2.0);
    for (final r in spec.ringRadii) {
      canvas.drawCircle(m.center, r * m.scale, wire);
    }
    for (var i = 0; i < 20; i++) {
      final angle = i * BoardSpec.segmentAngle + BoardSpec.segmentAngle / 2;
      canvas.drawLine(
        m.toCanvas(BoardPoint.polar(spec.outerBullRadius, angle)),
        m.toCanvas(BoardPoint.polar(spec.doubleOuterRadius, angle)),
        wire,
      );
    }
  }

  void _numbers(Canvas canvas, BoardCanvasMapping m) {
    final ringMiddle = (spec.doubleOuterRadius + displayRadiusMm) / 2;
    final fontSize =
        (displayRadiusMm - spec.doubleOuterRadius) * 0.55 * m.scale;
    for (var i = 0; i < 20; i++) {
      final tp = TextPainter(
        text: TextSpan(
          text: '${BoardSpec.segmentOrder[i]}',
          style: TextStyle(
            color: colors.numbers,
            fontSize: fontSize,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pos = m.toCanvas(
        BoardPoint.polar(ringMiddle, i * BoardSpec.segmentAngle),
      );
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
      tp.dispose();
    }
  }

  void _markers(Canvas canvas, BoardCanvasMapping m) {
    if (markers.isEmpty) return;
    final dot = Paint()..color = colors.marker;
    final ring = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final radius = (4 * m.scale).clamp(3.0, 8.0);
    for (final p in markers) {
      final o = m.toCanvas(p);
      canvas.drawCircle(o, radius, dot);
      canvas.drawCircle(o, radius, ring);
    }
  }

  @override
  bool shouldRepaint(DartboardPainter old) =>
      old.spec != spec ||
      old.colors != colors ||
      old.displayRadiusMm != displayRadiusMm ||
      !_sameSet(old.highlighted, highlighted) ||
      !_sameList(old.markers, markers);

  static bool _sameSet(Set<DartField> a, Set<DartField> b) =>
      a.length == b.length && a.containsAll(b);

  static bool _sameList(List<BoardPoint> a, List<BoardPoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
