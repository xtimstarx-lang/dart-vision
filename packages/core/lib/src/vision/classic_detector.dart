import 'dart:math' as math;
import 'dart:typed_data';

import '../board/board_point.dart';
import '../board/dart_field.dart';
import '../board/dartboard.dart';
import '../recording/capture.dart';
import 'board_view.dart';
import 'calibration.dart';
import 'change_image.dart';
import 'gray_frame.dart';
import 'image_point.dart';
import 'vision_config.dart';

/// Why a detected dart is uncertain.
enum DartDoubt {
  /// The tip is so close to a wire that the neighbouring field is possible.
  nearWire,

  /// The end that should be the tip is not the thin end.
  wideTip,

  /// The shadow of the dart lies nearly in line with it, so the exact end
  /// of the dart is hard to tell.
  shadowInLine,

  /// The board just in front of the visible end is as bright as the point,
  /// so the point may reach farther than can be seen.
  hiddenTip,

  /// The changed area is not as long and thin as a dart.
  shape,

  /// Parts of the dart are missing in the difference image.
  gaps,
}

/// A dart found by image processing.
class DetectedDart {
  /// Creates a dart.
  const DetectedDart({
    required this.tip,
    required this.direction,
    required this.expectedDirection,
    required this.point,
    required this.field,
    required this.confidence,
    required this.doubts,
    required this.support,
    required this.elongation,
    required this.lengthMm,
    required this.area,
    this.shadowAngleDegrees,
  });

  /// Tip in frame pixels (sensor orientation, whole frame).
  final ImagePoint tip;

  /// Unit vector along the dart in the image, from the tip to the flight.
  final ({double x, double y}) direction;

  /// Unit vector of the direction expected from the camera model.
  final ({double x, double y}) expectedDirection;

  /// Tip on the board in millimetres.
  final BoardPoint point;

  /// The field under the tip.
  final DartField field;

  /// How sure the detection is, 0–1: roughly the probability that [field]
  /// is right.
  final double confidence;

  /// What speaks against the result.
  final Set<DartDoubt> doubts;

  /// Share of the expected length found along the axis.
  final double support;

  /// Length ÷ width from the main axes of the dart's pixels, with the
  /// perspective shortening of the length removed.
  final double elongation;

  /// Visible length of the dart in millimetres (estimate from the camera
  /// model, assuming it sticks straight in).
  final double lengthMm;

  /// Changed pixels that belong to the dart, as indices into the analysed
  /// picture (`y · width + x`, see [BoardView.crop]).
  final Int32List area;

  /// Angle between the dart and its shadow in the image (0–90°), if the
  /// tip was found as their crossing.
  final double? shadowAngleDegrees;

  /// Angle between found and expected direction in degrees.
  double get tiltDegrees {
    final c =
        direction.x * expectedDirection.x + direction.y * expectedDirection.y;
    return math.acos(c.clamp(-1.0, 1.0)) * 180 / math.pi;
  }

  /// The dart as a prediction for recordings and matches.
  Prediction toPrediction({int? latencyMs}) => Prediction(
    method: 'classic',
    field: field,
    tip: tip,
    confidence: confidence,
    latencyMs: latencyMs,
  );

  @override
  String toString() =>
      'DetectedDart($field, $point, ${(confidence * 100).round()} %'
      '${doubts.isEmpty ? '' : ', ${doubts.map((d) => d.name).join('+')}'})';
}

/// Kind of a change between two still pictures.
enum ChangeKind {
  /// Nothing (relevant) changed.
  none,

  /// One or more new darts.
  darts,

  /// Something changed that does not look like a dart.
  unclear,

  /// A large part of the board changed: someone stands in front of it.
  large,
}

/// Result of [ClassicDetector.analyze].
class ChangeAnalysis {
  /// Creates a result.
  const ChangeAnalysis({
    required this.kind,
    required this.darts,
    required this.image,
    required this.differenceMicros,
    required this.searchMicros,
  });

  /// What happened.
  final ChangeKind kind;

  /// New darts, best first.
  final List<DetectedDart> darts;

  /// The difference image with thresholds and mask (for the debug view).
  final ChangeImage image;

  /// Time for the difference image, thresholds and areas.
  final int differenceMicros;

  /// Time for finding darts and tips.
  final int searchMicros;
}

/// Finds darts in the difference between two still pictures with classic
/// image processing (spec section 6.6), no machine learning.
///
/// The spec takes the end of the changed area that lies deepest in the
/// board, seen along the expected dart direction d, as the tip. That fails
/// as soon as the dart casts a shadow: the shadow starts at the tip and,
/// with a lamp above the board and the phone below it, runs on in just the
/// opposite direction. Therefore a simple *model* is fitted instead: a dart
/// starting at T (thin point, barrel, wide flight) in a direction close to
/// d(T), optionally with a shadow starting at the same T in any other
/// direction. The model that explains most of the changed pixels wins.
///
/// 1. Candidates: every changed pixel T from which a ray close to d(T) is
///    covered by changed pixels over the length of a dart.
/// 2. Score of a candidate: length of the changed lines it explains, minus
///    missing parts, minus a fixed cost for using a shadow at all.
/// 3. Refinement: weighted line fit through point and barrel. Without a
///    shadow the tip is where the difference along that line falls to half
///    its value; with a shadow it is where dart and shadow cross.
class ClassicDetector {
  /// Creates a detector for the board seen in [view].
  ClassicDetector(
    this.view, {
    this.config = const VisionConfig(),
    this.board = const Dartboard(),
  });

  /// Geometry of the picture.
  final BoardView view;

  /// Thresholds; may be changed at any time.
  VisionConfig config;

  /// Board used to turn the tip into a field.
  final Dartboard board;

  /// Length of the ray in mm: point, barrel and shaft of any dart.
  static const _rayMm = 90.0;

  /// Longest dart, visible part.
  static const _maxDartMm = 175.0;

  /// Longest shadow on the board that is looked for.
  static const _maxShadowMm = 150.0;

  /// Length of line a shadow must explain to be worth assuming one.
  static const _shadowCostMm = 14.0;

  /// Compares [current] with [reference] (both as returned by
  /// [BoardView.cropOf]) and looks for at most [maxDarts] new darts.
  ChangeAnalysis analyze(
    GrayFrame reference,
    GrayFrame current, {
    int maxDarts = 3,
  }) {
    final watch = Stopwatch()..start();
    final w = view.crop.width;
    final h = view.crop.height;
    final image = ChangeImage.compute(
      reference: reference.bytes,
      current: current.bytes,
      width: w,
      height: h,
      region: view.mask,
      regionCount: view.maskCount,
      config: config,
    );
    final differenceMicros = watch.elapsedMicroseconds;
    ChangeAnalysis result(ChangeKind kind, [List<DetectedDart>? darts]) =>
        ChangeAnalysis(
          kind: kind,
          darts: darts ?? const [],
          image: image,
          differenceMicros: differenceMicros,
          searchMicros: watch.elapsedMicroseconds - differenceMicros,
        );

    if (image.changedFraction > config.largeChangeFraction) {
      return result(ChangeKind.large);
    }
    if (image.blobs.isEmpty) return result(ChangeKind.none);
    final px = view.camera.pixelsPerMm(BoardPoint.origin);
    if (image.blobs.first.pixels.length > config.maxBlobMm2 * px * px) {
      return result(ChangeKind.large);
    }

    final darts = <DetectedDart>[];
    final mask = Uint8List.fromList(image.mask);
    while (darts.length < maxDarts) {
      final candidate = _search(mask, image.veil, w, h);
      if (candidate == null) break;
      final dart = _measure(candidate, image, mask, w, h);
      if (dart != null &&
          // The shadow of a dart starts at the same place: not a new dart.
          !darts.any((d) => d.point.distanceTo(dart.point) < 4)) {
        darts.add(dart);
      }
    }
    if (darts.isNotEmpty) return result(ChangeKind.darts, darts);
    // Tiny leftovers (a dart that moved a little) are not worth asking.
    final area = image.blobs.fold(0, (s, b) => s + b.pixels.length);
    return result(area > 150 * px * px ? ChangeKind.unclear : ChangeKind.none);
  }

  /// Finds the dart model that explains the changed pixels in [mask] best.
  _Candidate? _search(Uint8List mask, Uint8List veil, int w, int h) {
    final scale = view.camera.pixelsPerMm(BoardPoint.origin);
    final pixels = _Pixels.of(mask, veil, w, h, (5 * scale).round());
    if (pixels.length < 40) return null;

    // 1. The best ray per cell of 5 × 5 pixels.
    const angleStep = 5.0;
    final steps = (config.maxTiltDegrees / angleStep).floor();
    const raySamples = 24;
    const cell = 5;
    final cells = <int, _Candidate>{};
    for (var n = 0; n < pixels.length; n++) {
      final x = pixels.x[n];
      final y = pixels.y[n];
      if ((x + y).isOdd) continue;
      final p = view.boardAt(x.toDouble(), y.toDouble());
      if (p == null || p.radius > Calibration.motionRegionRadiusMm) continue;
      final v = view.camera.dartVector(p, heightMm: _rayMm);
      final len = math.sqrt(v.x * v.x + v.y * v.y);
      if (len < 12) continue;
      final key = (y ~/ cell) * w + x ~/ cell;
      for (var a = -steps; a <= steps; a++) {
        final r = a * angleStep * math.pi / 180;
        final dx = (v.x * math.cos(r) - v.y * math.sin(r)) / len;
        final dy = (v.x * math.sin(r) + v.y * math.cos(r)) / len;
        var hits = 0;
        for (var k = 1; k <= raySamples; k++) {
          final s = len * k / raySamples;
          final xi = (x + dx * s + 0.5).floor();
          final yi = (y + dy * s + 0.5).floor();
          if (xi >= 0 &&
              yi >= 0 &&
              xi < w &&
              yi < h &&
              mask[yi * w + xi] != 0) {
            hits++;
          }
        }
        final support = hits / raySamples;
        if (support < config.minDartSupport) continue;
        // Prefer directions near the expected one among equals.
        final rough = support - 0.05 * a.abs() / math.max(1, steps);
        final old = cells[key];
        if (old == null || rough > old.score) {
          cells[key] = _Candidate(
            line: _Line(x.toDouble(), y.toDouble(), dx, dy),
            support: support,
            score: rough,
            mm: len / _rayMm,
            across: view.camera.pixelsPerMm(p),
          );
        }
      }
    }
    if (cells.isEmpty) return null;

    // 2. Full model for each of them.
    _Candidate? best;
    for (final c in cells.values) {
      final full = _explain(c, pixels, mask, veil, w, h);
      if (best == null || full.score > best.score) best = full;
    }
    // 3. Small steps around the best one.
    for (final step in const [3.0, 1.5]) {
      var improved = true;
      for (var round = 0; improved && round < 6; round++) {
        improved = false;
        final base = best!;
        for (final along in const [-1.0, 0.0, 1.0]) {
          for (final aside in const [-1.0, 0.0, 1.0]) {
            for (final turn in const [-1.0, 0.0, 1.0]) {
              if (along == 0 && aside == 0 && turn == 0) continue;
              final l = base.line;
              final r = turn * step * math.pi / 180;
              final ex = l.ex * math.cos(r) - l.ey * math.sin(r);
              final ey = l.ex * math.sin(r) + l.ey * math.cos(r);
              final moved = _explain(
                _Candidate(
                  line: _Line(
                    l.x + (l.ex * along - l.ey * aside) * step,
                    l.y + (l.ey * along + l.ex * aside) * step,
                    ex,
                    ey,
                  ),
                  support: base.support,
                  score: 0,
                  mm: base.mm,
                  across: base.across,
                  shadow: base.shadow,
                ),
                pixels,
                mask,
                veil,
                w,
                h,
              );
              if (moved.score > best!.score + 0.05) {
                best = moved;
                improved = true;
              }
            }
          }
        }
      }
    }
    return best!.support < config.minDartSupport ? null : best;
  }

  /// Scores the dart [c], with and without a shadow. The score is in pixels
  /// of line length: every changed pixel counts 1 ÷ local width, so a thin
  /// point weighs as much as a wide flight of the same length.
  static _Candidate _explain(
    _Candidate c,
    _Pixels pixels,
    Uint8List mask,
    Uint8List veil,
    int w,
    int h,
  ) {
    final l = c.line;
    bool changed(double x, double y, {bool veiled = false}) {
      final xi = (x + 0.5).floor();
      final yi = (y + 0.5).floor();
      if (xi < 0 || yi < 0 || xi >= w || yi >= h) return false;
      final i = yi * w + xi;
      return mask[i] != 0 && (!veiled || veil[i] != 0);
    }

    const samples = 30;
    var hits = 0;
    for (var k = 0; k < samples; k++) {
      final p = l.at(_rayMm * c.mm * (k + 0.5) / samples);
      if (changed(p.x, p.y)) hits++;
    }
    final support = hits / samples;

    // Direction of the shadow: best covered line of darker pixels leaving
    // the tip, except ±20° around the dart.
    var cover = 0;
    var sx = 0.0;
    var sy = 0.0;
    const shadowSamples = 16;
    final r0 = 3.0 * c.across;
    final r1 = 42.0 * c.across;
    for (var a = 20; a <= 340; a += 3) {
      final r = a * math.pi / 180;
      final dx = l.ex * math.cos(r) - l.ey * math.sin(r);
      final dy = l.ex * math.sin(r) + l.ey * math.cos(r);
      var n = 0;
      for (var k = 0; k < shadowSamples; k++) {
        final q = r0 + (r1 - r0) * k / (shadowSamples - 1);
        if (changed(l.x + dx * q, l.y + dy * q, veiled: true)) n++;
      }
      if (n > cover) {
        cover = n;
        sx = dx;
        sy = dy;
      }
    }
    final hasShadow = cover >= shadowSamples * 0.4;

    var dart = 0.0;
    var shade = 0.0;
    for (var n = 0; n < pixels.length; n++) {
      final dx = pixels.x[n] - l.x;
      final dy = pixels.y[n] - l.y;
      final along = (dx * l.ex + dy * l.ey) / c.mm;
      if (along >= -1 && along <= _maxDartMm) {
        final aside = (dy * l.ex - dx * l.ey).abs() / c.across;
        if (aside <= _halfWidth(along)) {
          dart += pixels.weight[n];
          continue;
        }
      }
      if (hasShadow && pixels.veil[n] != 0) {
        final on = (dx * sx + dy * sy) / c.across;
        if (on >= 0 && on <= _maxShadowMm) {
          final off = (dy * sx - dx * sy).abs() / c.across;
          if (off <= math.min(22, 3 + 0.16 * on)) {
            shade += pixels.weight[n];
            continue;
          }
        }
      }
      // Too wide for a point: speaks against this tip.
      if (along >= -2 && along < 18) {
        final aside = (dy * l.ex - dx * l.ey).abs() / c.across;
        if (aside < 12) dart -= pixels.weight[n];
      }
    }
    final gain = shade - _shadowCostMm * c.across;
    return _Candidate(
      line: l,
      support: support,
      score: dart + math.max(0, gain) - 1.5 * (1 - support) * _rayMm * c.mm,
      mm: c.mm,
      across: c.across,
      shadow: hasShadow && gain > 0 ? _Line(l.x, l.y, sx, sy) : null,
    );
  }

  /// Half width in mm that belongs to a dart in the model, [s] mm from the
  /// tip.
  static double _halfWidth(double s) => s < 20
      ? 2.6
      : s < 85
      ? 5
      : s < 110
      ? 5 + (s - 85) * 0.68
      : 22;

  /// Refines [c], works out the field and removes the dart from [mask].
  DetectedDart? _measure(
    _Candidate c,
    ChangeImage image,
    Uint8List mask,
    int w,
    int h,
  ) {
    final mm = c.mm;
    // Pixels per mm across the dart (not foreshortened).
    final across = c.across;

    // 1. Axis: weighted line through point and barrel.
    _Line fitAxis(_Line line) => _fitLine(
      image,
      mask,
      line,
      from: 3 * mm,
      to: 70 * mm,
      halfWidth: 4.5 * across,
    );
    var axis = c.line;
    for (var pass = 0; pass < 3; pass++) {
      axis = fitAxis(axis);
    }

    // 2. Tip.
    final doubts = <DartDoubt>{};
    var shadow = c.shadow;
    double? shadowAngle;
    var sigma = config.tipSigmaMm;
    ImagePoint tip;
    if (shadow == null) {
      // Where the difference along the axis ends. If the board in front of
      // it is as bright as the point, the point may go on unseen: take the
      // middle of the possible range.
      final end = _endAlongAxis(image, axis, mm);
      final hidden = _hiddenBefore(image, axis, end, mm);
      tip = axis.at(end - hidden * mm / 2);
      if (hidden > 2) {
        doubts.add(DartDoubt.hiddenTip);
        sigma = math.sqrt(sigma * sigma + hidden * hidden / 12);
      }
    } else {
      // The end is hard to see, but the shadow starts exactly where the
      // point enters the board: cross both lines.
      tip = axis.at(0);
      for (var pass = 0; pass < 10; pass++) {
        shadow = _fitLine(
          image,
          mask,
          _Line(tip.x, tip.y, shadow!.ex, shadow.ey),
          from: 8 * across,
          to: 55 * across,
          halfWidth: (pass == 0 ? 5 : 4) * across,
          onlyVeil: true,
        );
        final s = axis.crossing(shadow);
        if (s == null || s.abs() > 15 * mm) break;
        tip = axis.at(s);
        axis = fitAxis(_Line(tip.x, tip.y, axis.ex, axis.ey));
        if (s.abs() < 0.1) break;
      }
      final sine = (axis.ex * shadow!.ey - axis.ey * shadow.ex).abs();
      shadowAngle = math.asin(math.min(1, sine)) * 180 / math.pi;
      // The flatter the lines cross, the less exact is the crossing.
      final flat = 0.5 / across / math.max(sine, 0.02);
      sigma = math.sqrt(sigma * sigma + flat * flat);
      if (shadowAngle < 12) doubts.add(DartDoubt.shadowInLine);
    }
    final tx = tip.x;
    final ty = tip.y;
    final ex = axis.ex;
    final ey = axis.ey;

    // 4. Shape of everything that belongs to the dart.
    final shape = _collect(mask, w, h, tx, ty, ex, ey, mm, across);
    if (shadow != null) {
      _erase(mask, w, h, tx, ty, shadow.ex, shadow.ey, across);
    }

    final point = view.boardAt(tx, ty);
    if (point == null || shape.area.length < 40) return null;
    if (point.radius > Calibration.motionRegionRadiusMm) return null;
    // Too short for a dart: noise, a moved wire, part of an old dart.
    if (shape.length < 50 || shape.elongation < config.minElongation) {
      return null;
    }

    final dv = view.camera.dartVector(point);
    final dl = math.sqrt(dv.x * dv.x + dv.y * dv.y);
    final expected = dl < 1e-6 ? (x: ex, y: ey) : (x: dv.x / dl, y: dv.y / dl);

    // 5. Confidence.
    final wire = board.distanceToNearestBoundary(point);
    // Probability that a tip measured this far from the wire really lies on
    // this side of it, for normally distributed errors.
    final onThisSide = 0.5 * (1 + _erf(wire / (sigma * math.sqrt2)));
    if (onThisSide < 0.8) doubts.add(DartDoubt.nearWire);
    var confidence = onThisSide;
    if (shape.frontWidth > 0.8 * shape.backWidth) {
      doubts.add(DartDoubt.wideTip);
      confidence *= 0.5;
    }
    if (shape.elongation < config.minElongation * 1.25) {
      doubts.add(DartDoubt.shape);
      confidence *= 0.8;
    }
    if (c.support < 0.8) {
      doubts.add(DartDoubt.gaps);
      confidence *= 0.7 + c.support * 0.3;
    }
    return DetectedDart(
      tip: ImagePoint(tx + view.crop.x, ty + view.crop.y),
      direction: (x: ex, y: ey),
      expectedDirection: expected,
      point: point,
      field: board.fieldAt(point),
      confidence: confidence,
      doubts: doubts,
      support: c.support,
      elongation: shape.elongation,
      lengthMm: shape.length,
      area: shape.area,
      shadowAngleDegrees: shadowAngle,
    );
  }

  /// Weighted least-squares line through the changed pixels between [from]
  /// and [to] pixels along [line] and at most [halfWidth] beside it.
  /// Returns [line] if there are too few pixels.
  static _Line _fitLine(
    ChangeImage image,
    Uint8List mask,
    _Line line, {
    required double from,
    required double to,
    required double halfWidth,
    bool onlyVeil = false,
  }) {
    var sw = 0.0;
    var ss = 0.0;
    var so = 0.0;
    var sss = 0.0;
    var sso = 0.0;
    _forStrip(
      image.width,
      image.height,
      line.x,
      line.y,
      line.ex,
      line.ey,
      from,
      to,
      halfWidth,
      (i, s, o) {
        if (mask[i] == 0 || (onlyVeil && image.veil[i] == 0)) return;
        // Root of the difference: the bright flight or a white field behind
        // the dart must not outweigh the thin point.
        final g = math.sqrt(image.difference[i]);
        sw += g;
        ss += g * s;
        so += g * o;
        sss += g * s * s;
        sso += g * s * o;
      },
    );
    final det = sw * sss - ss * ss;
    if (sw < 20 || det <= 1e-9) return line;
    final b = ((sw * sso - ss * so) / det).clamp(-0.5, 0.5);
    return line.moved((so - b * ss) / sw, b);
  }

  /// Calls [f] with pixel index, position along and across the axis for
  /// every pixel of a strip along the axis.
  static void _forStrip(
    int w,
    int h,
    double ox,
    double oy,
    double ex,
    double ey,
    double from,
    double to,
    double half,
    void Function(int index, double along, double across) f,
  ) {
    final ax = ox + ex * from;
    final ay = oy + ey * from;
    final bx = ox + ex * to;
    final by = oy + ey * to;
    final x0 = math.max(0, (math.min(ax, bx) - half).floor());
    final x1 = math.min(w - 1, (math.max(ax, bx) + half).ceil());
    final y0 = math.max(0, (math.min(ay, by) - half).floor());
    final y1 = math.min(h - 1, (math.max(ay, by) + half).ceil());
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        final dx = x - ox;
        final dy = y - oy;
        final s = dx * ex + dy * ey;
        if (s < from || s > to) continue;
        final o = dy * ex - dx * ey;
        if (o.abs() <= half) f(y * w + x, s, o);
      }
    }
  }

  /// Position of the dart's end along [axis] relative to its origin.
  static double _endAlongAxis(ChangeImage image, _Line axis, double mm) {
    const step = 0.25;
    final w = image.width;
    final h = image.height;
    final from = -25 * mm;
    final n = (40 * mm / step).floor() + 1;
    // Brightness difference on the axis, averaged over three pixels across.
    final p = Float64List(n);
    for (var i = 0; i < n; i++) {
      final c = axis.at(from + i * step);
      var sum = 0.0;
      for (final o in const [-0.8, 0.0, 0.8]) {
        sum += _bilinear(
          image.difference,
          w,
          h,
          c.x - axis.ey * o,
          c.y + axis.ex * o,
        );
      }
      p[i] = sum / 3;
    }

    // Outermost position still changed. Stretches without contrast (a wire,
    // a field as bright as the point) are bridged up to 8 mm if at least
    // 2 mm of change follow.
    final gap = (8 * mm / step).round();
    final least = math.max(3, (2 * mm / step).round());
    var end = ((4 * mm - from) / step).round();
    var run = 0;
    for (var i = end; i >= 0 && end - i <= gap + least; i--) {
      if (p[i] > image.low * 0.7) {
        run++;
        if (run >= least || end - i <= least) end = i;
      } else {
        run = 0;
      }
    }

    // Exact place: where the difference falls to half its local value.
    final inner = math.min(n - 1, end + (1 * mm / step).round());
    final local = p.sublist(
      inner,
      math.min(n, math.max(inner + 1, end + (4.5 * mm / step).round())),
    )..sort();
    final half = local[local.length ~/ 2] / 2;
    var i = inner;
    while (i > 0 && p[i - 1] >= half && i > end - 2 * mm / step) {
      i--;
    }
    if (i == 0 || p[i] <= p[i - 1]) return from + i * step;
    final f = ((p[i] - half) / (p[i] - p[i - 1])).clamp(0.0, 1.0);
    return from + (i - f) * step;
  }

  /// How many mm the point could go on unseen in front of its visible end
  /// at [end] pixels along [axis], because the board is as bright as the
  /// point there. At most 12 mm.
  ///
  /// If the visible end lies on a wire, that wire may be all that is seen
  /// of a point which goes on into a ring of its own brightness: the wire
  /// itself is skipped.
  double _hiddenBefore(ChangeImage image, _Line axis, double end, double mm) {
    final w = image.width;
    final h = image.height;
    final shades = <double>[];
    for (var s = 2.0; s <= 7; s += 0.5) {
      final p = axis.at(end + s * mm);
      shades.add(_bilinear(image.current, w, h, p.x, p.y));
    }
    shades.sort();
    final shade = shades[shades.length ~/ 2];
    final last = axis.at(end);
    final point = view.boardAt(last.x, last.y);
    final onWire = point != null && board.distanceToNearestBoundary(point) < 2;
    var hidden = 0.0;
    for (var s = 1.0; s <= 12; s += 0.5) {
      final p = axis.at(end - s * mm);
      final d = (_bilinear(image.reference, w, h, p.x, p.y) - shade).abs();
      if (d > image.low * 1.5) {
        if (onWire && hidden == 0 && s < 3) continue;
        break;
      }
      hidden = s;
    }
    return hidden;
  }

  /// Half width in mm of the area that belongs to a dart, [s] mm from the
  /// tip: narrow at the point, wide enough for the flight.
  static double _corridor(double s) => math.min(26, 3.5 + 0.17 * s);

  /// Collects the dart's pixels, removes them from [mask] and measures them.
  static _Shape _collect(
    Uint8List mask,
    int w,
    int h,
    double tx,
    double ty,
    double ex,
    double ey,
    double mm,
    double across,
  ) {
    final area = <int>[];
    var ss = 0.0;
    var so = 0.0;
    var sss = 0.0;
    var soo = 0.0;
    var sso = 0.0;
    var far = 0.0;
    var front = 0;
    var back = 0;
    _forStrip(w, h, tx, ty, ex, ey, -3 * mm, _maxDartMm * mm, 26 * across, (
      i,
      s,
      o,
    ) {
      if (mask[i] == 0) return;
      final along = s / mm;
      final aside = o / across;
      if (aside.abs() > _corridor(math.max(0, along))) return;
      mask[i] = 0;
      if (s < 0) return;
      area.add(i);
      ss += along;
      so += aside;
      sss += along * along;
      soo += aside * aside;
      sso += along * aside;
      far = math.max(far, along);
      if (along < 20) front++;
      if (along >= 20 && along < 130) back++;
    });
    final n = area.length;
    if (n < 3) return _Shape(Int32List(0), 0, 0, 0, 0);
    final ms = ss / n;
    final mo = so / n;
    final a = sss / n - ms * ms;
    final b = sso / n - ms * mo;
    final d = soo / n - mo * mo;
    // Eigenvalues of the 2 × 2 covariance matrix: squared half axes.
    final mean = (a + d) / 2;
    final root = math.sqrt((a - d) * (a - d) / 4 + b * b);
    final long = math.sqrt(math.max(0, mean + root));
    final short = math.sqrt(math.max(0.25, mean - root));
    final reach = math.min(far, 130.0);
    return _Shape(
      Int32List.fromList(area),
      far,
      long / short,
      front / (20 * mm),
      reach <= 20 ? 0 : back / ((reach - 20) * mm),
    );
  }

  /// Removes the shadow of a dart from [mask].
  static void _erase(
    Uint8List mask,
    int w,
    int h,
    double tx,
    double ty,
    double dx,
    double dy,
    double across,
  ) {
    _forStrip(w, h, tx, ty, dx, dy, 0, 170 * across, 26 * across, (i, s, o) {
      if (o.abs() / across <= _corridor(s / across)) mask[i] = 0;
    });
  }

  static double _bilinear(Uint8List img, int w, int h, double x, double y) {
    if (x < 0 || y < 0 || x >= w - 1 || y >= h - 1) return 0;
    final xi = x.floor();
    final yi = y.floor();
    final fx = x - xi;
    final fy = y - yi;
    final i = yi * w + xi;
    return (img[i] * (1 - fx) + img[i + 1] * fx) * (1 - fy) +
        (img[i + w] * (1 - fx) + img[i + w + 1] * fx) * fy;
  }

  /// Error function (Abramowitz & Stegun 7.1.26, error below 1.5 · 10⁻⁷).
  static double _erf(double x) {
    final t = 1 / (1 + 0.3275911 * x.abs());
    final y =
        1 -
        ((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t -
                        0.284496736) *
                    t +
                0.254829592) *
            t *
            math.exp(-x * x);
    return x < 0 ? -y : y;
  }
}

/// A directed line in the image: origin and unit vector.
class _Line {
  const _Line(this.x, this.y, this.ex, this.ey);

  final double x;
  final double y;
  final double ex;
  final double ey;

  /// The point [s] pixels along the line.
  ImagePoint at(double s) => ImagePoint(x + ex * s, y + ey * s);

  /// Where along the line the point closest to [p] is.
  double position(ImagePoint p) => (p.x - x) * ex + (p.y - y) * ey;

  /// The line whose distance from this one is `offset + slope · s`.
  _Line moved(double offset, double slope) {
    final l = math.sqrt(1 + slope * slope);
    return _Line(
      x - ey * offset,
      y + ex * offset,
      (ex - ey * slope) / l,
      (ey + ex * slope) / l,
    );
  }

  /// Where along this line [other] crosses it; `null` if they are nearly
  /// parallel (less than 7°) and the crossing would be a wild guess.
  double? crossing(_Line other) {
    // a + s·e = b + q·d  →  s = ((b − a) × d) / (e × d)
    final det = ex * other.ey - ey * other.ex;
    if (det.abs() < math.sin(7 * math.pi / 180)) return null;
    return ((other.x - x) * other.ey - (other.y - y) * other.ex) / det;
  }
}

/// A dart hypothesis: tip and direction ([line]), optionally a shadow.
class _Candidate {
  const _Candidate({
    required this.line,
    required this.support,
    required this.score,
    required this.mm,
    required this.across,
    this.shadow,
  });

  final _Line line;
  final double support;
  final double score;

  /// Image pixels per mm along the dart (shortened by perspective).
  final double mm;

  /// Image pixels per mm across the dart.
  final double across;
  final _Line? shadow;
}

/// The changed pixels as lists, with weights for the model score.
class _Pixels {
  const _Pixels(this.x, this.y, this.weight, this.veil);

  /// Collects the pixels of [mask]. The local width is estimated from the
  /// number of changed pixels in a window of ±[radius] pixels.
  factory _Pixels.of(Uint8List mask, Uint8List veil, int w, int h, int radius) {
    // Summed-area table: number of set pixels above and left of (x, y).
    final sums = Int32List((w + 1) * (h + 1));
    var n = 0;
    for (var y = 0; y < h; y++) {
      var row = 0;
      for (var x = 0; x < w; x++) {
        row += mask[y * w + x];
        sums[(y + 1) * (w + 1) + x + 1] = sums[y * (w + 1) + x + 1] + row;
      }
      n += row;
    }
    final px = Int32List(n);
    final py = Int32List(n);
    final weight = Float32List(n);
    final v = Uint8List(n);
    var k = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x;
        if (mask[i] == 0) continue;
        final x0 = math.max(0, x - radius);
        final y0 = math.max(0, y - radius);
        final x1 = math.min(w, x + radius + 1);
        final y1 = math.min(h, y + radius + 1);
        final count =
            sums[y1 * (w + 1) + x1] -
            sums[y0 * (w + 1) + x1] -
            sums[y1 * (w + 1) + x0] +
            sums[y0 * (w + 1) + x0];
        px[k] = x;
        py[k] = y;
        weight[k] = (2 * radius + 1) / math.max(count, radius);
        v[k++] = veil[i];
      }
    }
    return _Pixels(px, py, weight, v);
  }

  final Int32List x;
  final Int32List y;
  final Float32List weight;
  final Uint8List veil;

  int get length => x.length;
}

class _Shape {
  const _Shape(
    this.area,
    this.length,
    this.elongation,
    this.frontWidth,
    this.backWidth,
  );

  final Int32List area;
  final double length;
  final double elongation;

  /// Mean width of the first 20 mm in pixels.
  final double frontWidth;

  /// Mean width behind that.
  final double backWidth;
}
