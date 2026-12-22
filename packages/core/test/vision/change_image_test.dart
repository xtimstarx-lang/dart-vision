import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:test/test.dart';

const _w = 120;
const _h = 90;

/// SYNTHETIC picture: a gradient with a hard vertical edge, noise, and
/// optionally filled rectangles `(x, y, width, height, value)`.
Uint8List _picture({
  int seed = 1,
  double noise = 2,
  double gain = 1,
  double offset = 0,
  int edge = 60,
  List<(int, int, int, int, int)> blocks = const [],
}) {
  final r = math.Random(seed);
  final out = Uint8List(_w * _h);
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      var v = (x < edge ? 60.0 : 160.0) + y / 3;
      for (final (bx, by, bw, bh, value) in blocks) {
        if (x >= bx && x < bx + bw && y >= by && y < by + bh) {
          v = value.toDouble();
        }
      }
      final n = (r.nextDouble() + r.nextDouble() + r.nextDouble() - 1.5) * 2;
      out[y * _w + x] = (v * gain + offset + n * noise).round().clamp(0, 255);
    }
  }
  return out;
}

ChangeImage _compare(Uint8List a, Uint8List b, {Uint8List? region}) =>
    ChangeImage.compute(
      reference: a,
      current: b,
      width: _w,
      height: _h,
      region: region ?? (Uint8List(_w * _h)..fillRange(0, _w * _h, 1)),
      regionCount: region == null ? _w * _h : region.fold(0, (s, v) => s + v),
    );

void main() {
  test('noise alone is no change', () {
    final c = _compare(_picture(), _picture(seed: 2));
    expect(c.blobs, isEmpty);
    expect(c.changedFraction, lessThan(0.001));
    expect(c.sigma, inInclusiveRange(0.3, 1.5));
  });

  test('brightness changes of the whole picture are matched', () {
    final c = _compare(_picture(), _picture(seed: 2, gain: 0.8, offset: 12));
    expect(c.gain, closeTo(1.25, 0.03));
    expect(c.offset, closeTo(-15, 3));
    expect(c.blobs, isEmpty);
  });

  test('a vibration of half a pixel at an edge is tolerated', () {
    // Half a pixel: the pixels at the edge have the mean of both sides.
    final moved = _picture(seed: 2, noise: 0);
    for (var y = 0; y < _h; y++) {
      moved[y * _w + 60] = 110 + y ~/ 3;
    }
    expect(_compare(_picture(noise: 0), moved).blobs, isEmpty);
  });

  test('blobs: size, order, faint parts and dropped specks', () {
    final c = _compare(
      _picture(),
      _picture(
        seed: 2,
        blocks: [
          (10, 10, 30, 5, 200), // large and clear
          (80, 40, 10, 10, 20), // smaller and clear
          (10, 60, 14, 3, 92), // faint
          (100, 10, 1, 1, 0), // a single pixel: not listed
        ],
      ),
    );
    expect(c.blobs, hasLength(2));
    expect(c.blobs[0].pixels.length, inInclusiveRange(150, 240));
    expect(c.blobs[1].pixels.length, inInclusiveRange(100, 150));
    expect(c.blobs[0].corePixels, greaterThan(100));
    expect(c.mask[12 * _w + 20], 1);
    expect(c.mask[61 * _w + 16], 1, reason: 'faint parts stay in the mask');
    // The faint and the dark block could be shadows? Only the faint one
    // became darker by 5–60 %.
    expect(c.veil[12 * _w + 20], 0);
    expect(c.low, lessThan(c.high));
  });

  test('a shadow is marked as veil, an object is not', () {
    final ref = _picture(noise: 0);
    final cur = Uint8List.fromList(ref);
    for (var y = 20; y < 30; y++) {
      for (var x = 70; x < 110; x++) {
        cur[y * _w + x] = (cur[y * _w + x] * 0.65).round(); // shadow
        cur[(y + 30) * _w + x] = 10; // black barrel
      }
    }
    final c = _compare(ref, cur);
    expect(c.veil[25 * _w + 90], 1);
    expect(c.veil[55 * _w + 90], 0);
    expect(c.blobs, hasLength(2));
  });

  test('changes outside the region do not count', () {
    final region = Uint8List(_w * _h)..fillRange(0, 45 * _w, 1);
    final c = _compare(
      _picture(),
      _picture(seed: 2, blocks: [(20, 60, 40, 10, 250)]),
      region: region,
    );
    expect(c.blobs, isEmpty);
    // Nothing to look at: no crash.
    final none = _compare(
      _picture(),
      _picture(seed: 2),
      region: Uint8List(_w * _h),
    );
    expect(none.changedFraction, 0);
    expect(none.gain, 1);
  });

  test('Otsu splits two groups', () {
    final hist = Int32List(256);
    for (var v = 0; v < 10; v++) {
      hist[v] = 1000;
    }
    for (var v = 90; v < 100; v++) {
      hist[v] = 100;
    }
    expect(otsuThreshold(hist), inInclusiveRange(9, 89));
    expect(otsuThreshold(Int32List(256)), 0);
  });
}
