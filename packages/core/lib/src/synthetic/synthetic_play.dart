import 'dart:math' as math;

import '../vision/gray_frame.dart';
import 'synthetic_board.dart';

/// Films a SYNTHETIC player: produces the frames of throws, bounce-outs, a
/// hand in the picture and darts being pulled, one after another on one
/// clock.
class SyntheticPlay {
  /// Creates a player in front of [board].
  SyntheticPlay(this.board, {this.framesPerSecond = 15, this.lamp});

  /// The board that is filmed.
  final SyntheticBoard board;

  /// Frames per second of the camera.
  final double framesPerSecond;

  /// Light that casts shadows, if any.
  final SyntheticLamp? lamp;

  /// Darts currently in the board.
  final List<SyntheticDart> darts = [];

  int _frame = 0;

  /// Time of the next frame in microseconds.
  int get now => (_frame * 1e6 / framesPerSecond).round();

  GrayFrame _shoot({SyntheticHand? hand, double gain = 1}) {
    final t = now;
    _frame++;
    return board.render(
      darts: darts,
      lamp: lamp,
      hand: hand,
      gain: gain,
      timestampMicros: t,
    );
  }

  int _count(double seconds) =>
      math.max(1, (seconds * framesPerSecond).round());

  /// Nothing moves. [gain] is the brightness of the picture.
  Iterable<GrayFrame> quiet(double seconds, {double gain = 1}) sync* {
    for (var i = _count(seconds); i > 0; i--) {
      yield _shoot(gain: gain);
    }
  }

  /// Something small flies towards the board.
  Iterable<GrayFrame> _flight() sync* {
    for (var i = 0; i < 2; i++) {
      yield _shoot(
        hand: SyntheticHand(
          x: board.camera.width * (0.35 + 0.1 * i),
          y: board.camera.height * 0.4,
          radiusX: 60,
          radiusY: 25,
          shade: 70,
        ),
      );
    }
  }

  /// [dart] flies in and sticks.
  Iterable<GrayFrame> throwDart(SyntheticDart dart) sync* {
    yield* _flight();
    darts.add(dart);
    yield _shoot();
  }

  /// A dart hits a wire and falls to the floor.
  Iterable<GrayFrame> bounceOut() => _flight();

  /// A hand moves around in front of the board.
  Iterable<GrayFrame> hand(double seconds) sync* {
    final n = _count(seconds);
    for (var i = 0; i < n; i++) {
      yield _shoot(hand: _handAt(i / n));
    }
  }

  /// A hand that does not move.
  Iterable<GrayFrame> restingHand(double seconds) sync* {
    for (var i = _count(seconds); i > 0; i--) {
      yield _shoot(hand: _handAt(0.5));
    }
  }

  /// The player walks up and pulls the darts; the last [leave] darts stay.
  Iterable<GrayFrame> pull({int leave = 0, double seconds = 2}) sync* {
    yield* hand(seconds / 2);
    darts.removeRange(0, darts.length - leave);
    yield* hand(seconds / 2);
  }

  SyntheticHand _handAt(double f) => SyntheticHand(
    x: board.camera.width * (0.35 + 0.3 * math.sin(f * 9).abs()),
    y: board.camera.height * (0.45 + 0.1 * math.cos(f * 7)),
  );
}
