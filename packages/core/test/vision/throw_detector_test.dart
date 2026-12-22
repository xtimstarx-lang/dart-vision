import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:dart_vision_core/synthetic.dart';
import 'package:test/test.dart';

/// Runs SYNTHETIC frames through the whole pipeline and collects events.
class _Rig {
  _Rig({SyntheticLamp? lamp, VisionConfig config = const VisionConfig()})
    : play = SyntheticPlay(_board, lamp: lamp),
      pipeline = VisionPipeline(config: config) {
    pipeline.startDetection(_board.calibration.withAnchors(_board.render()));
  }

  static final _board = SyntheticBoard(SyntheticCamera.placed());

  final SyntheticPlay play;
  final VisionPipeline pipeline;
  PipelineResult? last;

  ThrowDetector get detector => pipeline.detector!;

  List<TurnEvent> run(Iterable<GrayFrame> frames) {
    final events = <TurnEvent>[];
    for (final f in frames) {
      last = pipeline.process(f);
      events.addAll(last!.events);
    }
    return events;
  }
}

void main() {
  final t20 = SyntheticDart(BoardPoint.polar(103, 1));
  final s5 = SyntheticDart(BoardPoint.polar(130, 341), tiltDegrees: 6);
  final d16 = SyntheticDart(
    BoardPoint.polar(166, 235),
    tiltDegrees: 4,
    tiltTowards: 20,
    style: DartStyle.medium,
  );

  test('a whole turn: three darts, pull, next turn', () {
    final rig = _Rig();
    expect(rig.run(rig.play.quiet(1)).single, isA<BoardLearned>());
    expect(rig.last!.phase, TurnPhase.waiting);

    for (final (i, d) in [t20, s5, d16].indexed) {
      final events = rig.run([
        ...rig.play.throwDart(d),
        ...rig.play.quiet(0.8),
      ]);
      final found = events.single as DartsFound;
      expect(found.darts.single.field, d.field);
      expect(found.darts.single.point.distanceTo(d.tip), lessThan(2));
      expect(found.latencyMicros, lessThan(1000000));
      expect(rig.last!.dartsInTurn, i + 1);
    }
    expect(rig.last!.phase, TurnPhase.turnComplete);

    // The game reports the end of the turn as well; no difference.
    rig.detector.automaton.endTurn();
    expect(rig.run(rig.play.quiet(0.5)), isEmpty);

    // One dart is forgotten.
    expect(
      rig.run([...rig.play.pull(leave: 1), ...rig.play.quiet(1)]).last,
      isA<DartsLeft>(),
    );
    final cleared = rig.run([...rig.play.pull(), ...rig.play.quiet(1)]).last;
    expect(cleared, isA<BoardCleared>().having((e) => e.early, 'early', false));
    expect(rig.last!.phase, TurnPhase.waiting);
    expect(rig.last!.dartsInTurn, 0);

    final next = rig.run([...rig.play.throwDart(s5), ...rig.play.quiet(0.8)]);
    expect((next.single as DartsFound).darts.single.field, s5.field);
  });

  test('bounce-out, hand in the picture and two darts at once', () {
    final rig = _Rig()..pipeline.keepSnapshots = true;
    rig.run(rig.play.quiet(1));
    expect(
      rig.run([...rig.play.bounceOut(), ...rig.play.quiet(0.8)]).single,
      isA<NothingFound>(),
    );
    expect(rig.last!.dartsInTurn, 0);

    // Somebody stands still in front of the board, then leaves.
    final events = rig.run([...rig.play.hand(0.5), ...rig.play.restingHand(3)]);
    expect(events.single, isA<BoardOccluded>());
    expect(rig.last!.phase, TurnPhase.occluded);
    expect(
      rig.run([...rig.play.hand(0.5), ...rig.play.quiet(1)]).single,
      isA<NothingFound>(),
    );

    DetectionSnapshot? snapshot;
    final frames = [
      ...rig.play.throwDart(t20),
      ...rig.play.throwDart(d16),
      ...rig.play.quiet(0.8),
    ];
    final both = <TurnEvent>[];
    for (final f in frames) {
      both.addAll(rig.run([f]));
      snapshot ??= rig.last!.snapshot;
    }
    final darts = (both.single as DartsFound).darts;
    expect(darts.map((d) => d.field.label).toSet(), {'T20', 'D16'});
    expect(rig.last!.dartsInTurn, 2);
    expect(snapshot!.analysis.darts, hasLength(2));
    expect(snapshot.picture.width, rig.detector.view.crop.width);
    expect(snapshot.lost, isEmpty);
  });

  test('darts pulled early, one after the other', () {
    final rig = _Rig();
    rig.run(rig.play.quiet(1));
    for (final d in [t20, d16]) {
      rig.run([...rig.play.throwDart(d), ...rig.play.quiet(0.8)]);
    }
    final first = rig.run([...rig.play.pull(leave: 1), ...rig.play.quiet(1)]);
    expect((first.single as DartsLost).darts.single.field, t20.field);
    final second = rig.run([...rig.play.pull(), ...rig.play.quiet(1)]);
    expect(
      second.single,
      isA<BoardCleared>().having((e) => e.early, 'early', true),
    );
  });

  test('works with shadows and follows slow changes of the light', () {
    final rig = _Rig(lamp: const SyntheticLamp());
    rig.run(rig.play.quiet(1));
    for (var i = 0; i < 12; i++) {
      expect(rig.run(rig.play.quiet(1, gain: 1 - i * 0.01)), isEmpty);
    }
    final events = rig.run([
      ...rig.play.throwDart(s5),
      ...rig.play.quiet(0.8, gain: 0.89),
    ]);
    final dart = (events.last as DartsFound).darts.single;
    expect(dart.field, s5.field);
    expect(dart.shadowAngleDegrees, isNotNull);
    expect(dart.toPrediction(latencyMs: 5).toJson(), {
      'method': 'classic',
      'tipPx': [dart.tip.x, dart.tip.y],
      'field': 'S5',
      'confidence': dart.confidence,
      'latencyMs': 5,
    });
  });

  test('notices that the phone was moved', () {
    final board = SyntheticBoard(SyntheticCamera.placed(), noiseSigma: 1);
    final calibration = board.calibration.withAnchors(board.render());
    for (final (shift, moved) in [((0.5, -0.8), false), ((3.0, 2.0), true)]) {
      final p = VisionPipeline()..startDetection(calibration);
      final events = [
        for (var i = 0; i < 10; i++)
          ...p
              .process(board.render(shift: shift, timestampMicros: i * 66000))
              .events,
      ];
      expect(events.whereType<BoardLearned>(), hasLength(1));
      final m = events.whereType<CameraMoved>();
      expect(m, hasLength(moved ? 1 : 0));
      if (moved) expect(m.single.pixels, closeTo(3.6, 0.3));
    }
  });

  test('notices during a turn that the phone was knocked', () {
    final board = SyntheticBoard(SyntheticCamera.placed(), noiseSigma: 1);
    final calibration = board.calibration.withAnchors(board.render());
    for (final (shift, pixels) in [
      ((4.0, 3.0), closeTo(5, 0.4)),
      // Too far to find the anchors again: reported after a while.
      ((60.0, 25.0), isNull),
    ]) {
      final p = VisionPipeline()..startDetection(calibration);
      final events = <TurnEvent>[];
      var t = 0;
      void film(int frames, {(double, double) shift = (0, 0)}) {
        for (var i = 0; i < frames; i++) {
          final f = board.render(
            darts: [if (t > 1000000) t20],
            shift: shift,
            timestampMicros: t += 66667,
          );
          events.addAll(p.process(f).events);
        }
      }

      film(30);
      expect(events.whereType<DartsFound>(), hasLength(1));
      expect(events.whereType<CameraMoved>(), isEmpty);
      film(150, shift: shift);
      expect(events.whereType<CameraMoved>().single.pixels, pixels);
    }
  });

  test(
    'a new field of view learns the board again; other sizes are skipped',
    () {
      final rig = _Rig();
      rig.run(rig.play.quiet(1));
      rig.pipeline.config = rig.pipeline.config.copyWith(minConfidence: 0.7);
      expect(rig.detector.automaton.phase, TurnPhase.waiting);
      rig.pipeline.config = rig.pipeline.config.copyWith(hFovDegrees: 70);
      expect(rig.detector.automaton.phase, TurnPhase.learning);
      expect(rig.run(rig.play.quiet(1)).single, isA<BoardLearned>());
      rig.pipeline.reset();
      expect(rig.detector.automaton.phase, TurnPhase.waiting);
      rig.detector.relearn();
      expect(rig.detector.automaton.phase, TurnPhase.learning);
      final r = rig.pipeline.process(GrayFrame.filled(640, 360, 90));
      expect(r.phase, isNull);
      rig.pipeline.stopDetection();
      expect(rig.pipeline.detector, isNull);
      expect(
        () =>
            BoardView(_Rig._board.calibration)
                .cropOf(GrayFrame.filled(640, 360, 90)),
        throwsArgumentError,
      );
    },
  );
}
