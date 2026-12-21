import 'dart:math' as math;

import '../board/board_point.dart';
import 'image_point.dart';

/// Thrown when points do not determine a homography (e.g. three of them on
/// one line).
class DegenerateHomographyException implements Exception {
  /// Creates the exception.
  const DegenerateHomographyException(this.message);

  /// What went wrong.
  final String message;

  @override
  String toString() => 'DegenerateHomographyException: $message';
}

/// A plane-to-plane projective mapping (3×3 matrix, row-major).
///
/// A point (x, y) maps to (u, v) with
/// `u = (h0·x + h1·y + h2) / w`, `v = (h3·x + h4·y + h5) / w`,
/// `w = h6·x + h7·y + h8`. Every perspective view of a flat object (the
/// dartboard) is such a mapping, so four known points are enough to convert
/// any camera pixel into board millimetres.
class Homography {
  /// Wraps a row-major 3×3 matrix.
  Homography(List<double> m) : m = List.unmodifiable(m) {
    if (m.length != 9) throw ArgumentError('A homography has 9 entries');
  }

  /// Restores a homography from [toJson].
  factory Homography.fromJson(List<Object?> json) =>
      Homography([for (final v in json) (v! as num).toDouble()]);

  /// Computes the homography that maps every `from[i]` to `to[i]`.
  ///
  /// Direct Linear Transformation (DLT) with h8 = 1 and Hartley
  /// normalisation: both point sets are first moved to their centroid and
  /// scaled to a mean distance of √2, which makes the linear system well
  /// conditioned. With exactly 4 points the 8×8 system is solved exactly
  /// (Gaussian elimination with partial pivoting); with more points in the
  /// least-squares sense via the normal equations AᵀA·h = Aᵀb.
  factory Homography.fromPoints(
    List<(double, double)> from,
    List<(double, double)> to,
  ) {
    if (from.length != to.length) {
      throw ArgumentError('Point lists differ in length');
    }
    if (from.length < 4) {
      throw ArgumentError('At least 4 point pairs are needed');
    }
    final tf = _normalisation(from);
    final tt = _normalisation(to);
    final a = <List<double>>[];
    final b = <double>[];
    for (var i = 0; i < from.length; i++) {
      final (x, y) = _apply(tf, from[i].$1, from[i].$2);
      final (u, v) = _apply(tt, to[i].$1, to[i].$2);
      a
        ..add([x, y, 1, 0, 0, 0, -u * x, -u * y])
        ..add([0, 0, 0, x, y, 1, -v * x, -v * y]);
      b
        ..add(u)
        ..add(v);
    }
    List<double> h;
    if (from.length == 4) {
      h = solveLinear(a, b);
    } else {
      // Normal equations: (AᵀA) h = Aᵀb.
      final ata = List.generate(8, (_) => List<double>.filled(8, 0));
      final atb = List<double>.filled(8, 0);
      for (var r = 0; r < a.length; r++) {
        final row = a[r];
        for (var i = 0; i < 8; i++) {
          atb[i] += row[i] * b[r];
          for (var j = 0; j < 8; j++) {
            ata[i][j] += row[i] * row[j];
          }
        }
      }
      h = solveLinear(ata, atb);
    }
    final normalised = Homography([...h, 1]);
    // Undo the normalisation: H = T_to⁻¹ · Hn · T_from.
    return (Homography(tt).inverse() * normalised * Homography(tf))
        .normalised();
  }

  /// The homography that maps image pixels to board millimetres.
  factory Homography.imageToBoard(
    List<ImagePoint> image,
    List<BoardPoint> board,
  ) => Homography.fromPoints(
    [for (final p in image) (p.x, p.y)],
    [for (final p in board) (p.x, p.y)],
  );

  /// Identity mapping.
  static final Homography identity = Homography([1, 0, 0, 0, 1, 0, 0, 0, 1]);

  /// The 9 matrix entries, row by row.
  final List<double> m;

  /// Maps (x, y). Returns `null` for points on the horizon (w ≈ 0).
  (double, double)? map(double x, double y) {
    final w = m[6] * x + m[7] * y + m[8];
    if (w.abs() < 1e-12) return null;
    return ((m[0] * x + m[1] * y + m[2]) / w, (m[3] * x + m[4] * y + m[5]) / w);
  }

  /// The homogeneous coordinate w for (x, y); its sign tells on which side
  /// of the camera a point lies.
  double wOf(double x, double y) => m[6] * x + m[7] * y + m[8];

  /// Maps an image point to the board (for an image→board homography).
  BoardPoint? toBoard(ImagePoint p) {
    final r = map(p.x, p.y);
    return r == null ? null : BoardPoint(r.$1, r.$2);
  }

  /// Maps a board point to the image (for a board→image homography).
  ImagePoint? toImage(BoardPoint p) {
    final r = map(p.x, p.y);
    return r == null ? null : ImagePoint(r.$1, r.$2);
  }

  /// Determinant of the matrix.
  double get determinant =>
      m[0] * (m[4] * m[8] - m[5] * m[7]) -
      m[1] * (m[3] * m[8] - m[5] * m[6]) +
      m[2] * (m[3] * m[7] - m[4] * m[6]);

  /// The inverse mapping (adjugate ÷ determinant).
  Homography inverse() {
    final det = determinant;
    if (det.abs() < 1e-15) {
      throw const DegenerateHomographyException('Matrix is singular');
    }
    final i = [
      m[4] * m[8] - m[5] * m[7],
      m[2] * m[7] - m[1] * m[8],
      m[1] * m[5] - m[2] * m[4],
      m[5] * m[6] - m[3] * m[8],
      m[0] * m[8] - m[2] * m[6],
      m[2] * m[3] - m[0] * m[5],
      m[3] * m[7] - m[4] * m[6],
      m[1] * m[6] - m[0] * m[7],
      m[0] * m[4] - m[1] * m[3],
    ];
    return Homography([for (final v in i) v / det]).normalised();
  }

  /// Matrix product: (this * other) maps with [other] first.
  Homography operator *(Homography other) {
    final a = m;
    final b = other.m;
    return Homography([
      for (var r = 0; r < 3; r++)
        for (var c = 0; c < 3; c++)
          a[r * 3] * b[c] + a[r * 3 + 1] * b[3 + c] + a[r * 3 + 2] * b[6 + c],
    ]);
  }

  /// The same mapping scaled so that the last entry is 1 (or, if that is
  /// about 0, so that the largest entry is 1).
  Homography normalised() {
    var s = m[8];
    if (s.abs() < 1e-12) {
      s = m.reduce((a, b) => a.abs() > b.abs() ? a : b);
    }
    return Homography([for (final v in m) v / s]);
  }

  /// JSON representation (9 numbers).
  List<double> toJson() => List.of(m);

  @override
  String toString() => 'Homography($m)';

  /// Similarity transform that moves [points] to centroid 0 and mean
  /// distance √2 (Hartley normalisation), as a row-major 3×3 matrix.
  static List<double> _normalisation(List<(double, double)> points) {
    var cx = 0.0;
    var cy = 0.0;
    for (final (x, y) in points) {
      cx += x;
      cy += y;
    }
    cx /= points.length;
    cy /= points.length;
    var d = 0.0;
    for (final (x, y) in points) {
      d += math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy));
    }
    d /= points.length;
    if (d < 1e-12) {
      throw const DegenerateHomographyException('All points coincide');
    }
    final s = math.sqrt2 / d;
    return [s, 0, -s * cx, 0, s, -s * cy, 0, 0, 1];
  }

  static (double, double) _apply(List<double> t, double x, double y) =>
      (t[0] * x + t[1] * y + t[2], t[3] * x + t[4] * y + t[5]);
}

/// Solves `a · x = b` by Gaussian elimination with partial pivoting.
/// [a] and [b] are copied. Throws [DegenerateHomographyException] if the
/// system has no unique solution.
List<double> solveLinear(List<List<double>> a, List<double> b) {
  final n = b.length;
  final m = [for (final row in a) List<double>.of(row)];
  final v = List<double>.of(b);
  var scale = 0.0;
  for (final row in m) {
    for (final x in row) {
      scale = math.max(scale, x.abs());
    }
  }
  final eps = 1e-12 * (scale == 0 ? 1 : scale);
  for (var col = 0; col < n; col++) {
    var pivot = col;
    for (var r = col + 1; r < n; r++) {
      if (m[r][col].abs() > m[pivot][col].abs()) pivot = r;
    }
    if (m[pivot][col].abs() <= eps) {
      throw const DegenerateHomographyException('Linear system is singular');
    }
    if (pivot != col) {
      final t = m[pivot];
      m[pivot] = m[col];
      m[col] = t;
      final tv = v[pivot];
      v[pivot] = v[col];
      v[col] = tv;
    }
    for (var r = col + 1; r < n; r++) {
      final f = m[r][col] / m[col][col];
      if (f == 0) continue;
      for (var c = col; c < n; c++) {
        m[r][c] -= f * m[col][c];
      }
      v[r] -= f * v[col];
    }
  }
  final x = List<double>.filled(n, 0);
  for (var r = n - 1; r >= 0; r--) {
    var s = v[r];
    for (var c = r + 1; c < n; c++) {
      s -= m[r][c] * x[c];
    }
    x[r] = s / m[r][r];
  }
  return x;
}
