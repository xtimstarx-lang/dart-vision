import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:material_ui/material_ui.dart';

import '../camera/vision_stats.dart';

/// Line chart of the motion share over the last seconds, with the
/// "moving" limit as a dashed line. The y axis ends at [maxMotion] so small
/// motions stay visible.
class MotionChart extends StatelessWidget {
  /// Creates the chart.
  const MotionChart({
    super.key,
    required this.samples,
    required this.limit,
    this.maxMotion = 0.05,
  });

  /// Samples, oldest first.
  final List<MotionSample> samples;

  /// Motion share from which a frame counts as moving.
  final double limit;

  /// Top of the y axis.
  final double maxMotion;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 96,
      width: double.infinity,
      child: CustomPaint(
        painter: _MotionPainter(
          samples: samples,
          limit: limit,
          maxMotion: maxMotion,
          line: scheme.primary,
          moving: scheme.error,
          grid: scheme.outlineVariant,
        ),
      ),
    );
  }
}

class _MotionPainter extends CustomPainter {
  _MotionPainter({
    required this.samples,
    required this.limit,
    required this.maxMotion,
    required this.line,
    required this.moving,
    required this.grid,
  });

  final List<MotionSample> samples;
  final double limit;
  final double maxMotion;
  final Color line;
  final Color moving;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    double y(double m) => size.height * (1 - (m / maxMotion).clamp(0, 1));
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = grid
        ..style = PaintingStyle.stroke,
    );
    final limitY = y(limit);
    final dash = Paint()
      ..color = moving
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, limitY), Offset(x + 4, limitY), dash);
    }
    if (samples.length < 2) return;
    final dx = size.width / (VisionStatsCollector.historyLength - 1);
    final start = size.width - dx * (samples.length - 1);
    final path = Path()..moveTo(start, y(samples.first.motion));
    for (var i = 1; i < samples.length; i++) {
      path.lineTo(start + dx * i, y(samples[i].motion));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_MotionPainter old) => true;
}
