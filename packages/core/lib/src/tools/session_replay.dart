import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../evaluation/evaluation.dart';
import '../recording/capture.dart';
import '../recording/crop_rect.dart';
import '../recording/recording_session.dart';
import '../vision/board_view.dart';
import '../vision/classic_detector.dart';
import '../vision/gray_frame.dart';
import '../vision/vision_config.dart';

/// Result of running the dart detection again over a recorded session.
class SessionReplay {
  /// Creates a result.
  const SessionReplay({
    required this.session,
    required this.report,
    required this.samples,
    required this.falseAlarms,
    required this.falseAlarmCaptures,
    required this.withoutPicture,
    required this.millis,
  });

  /// The session with the new predictions; prediction k belongs to labelled
  /// dart k.
  final RecordingSession session;

  /// Accuracy over all labelled darts in the board.
  final EvaluationReport report;

  /// The single darts behind [report].
  final List<EvaluationSample> samples;

  /// Darts "found" where none was labelled.
  final int falseAlarms;

  /// Captures without a new dart that were looked at for [falseAlarms].
  final int falseAlarmCaptures;

  /// Labelled captures left out because a picture is missing.
  final int withoutPicture;

  /// Mean time per capture on this machine (not on the phone).
  final double millis;

  /// Text for the console.
  String summary() {
    final darts = report.count + report.missed;
    return [
      'Erkennung über ${session.captures.length} Aufnahmen neu gerechnet: '
          '${report.fieldCorrect} von $darts Darts mit richtigem Feld'
          '${darts == 0 ? '' : ' (${(100 * report.fieldAccuracyOfAll).toStringAsFixed(1)} %)'}, '
          '${report.missed} nicht gefunden',
      'Fehlalarme: $falseAlarms in $falseAlarmCaptures Aufnahmen ohne '
          'neuen Pfeil; ${millis.toStringAsFixed(0)} ms pro Aufnahme auf '
          'diesem Rechner',
      if (withoutPicture > 0)
        '$withoutPicture gelabelte Aufnahmen ohne Bilder ausgelassen',
      if (darts > 0) report.summaryCsv().trim(),
    ].join('\n');
  }
}

/// Runs the classic detection over the pictures before and after every
/// labelled capture of [session] and compares the result with the labels.
///
/// This is how thresholds are tuned with real throws: record once, evaluate
/// as often as needed. [picture] returns the bytes of a JPEG by its name,
/// or `null` if there is none.
SessionReplay replaySession(
  RecordingSession session,
  Uint8List? Function(String name) picture, {
  VisionConfig? config,
}) {
  final settings = config ?? session.meta.visionConfig;
  final calibration = session.meta.calibration;
  final detectors = <CropRect, ClassicDetector>{};
  final captures = <Capture>[];
  final watch = Stopwatch();
  var looked = 0;
  var missed = 0;
  var falseAlarms = 0;
  var falseAlarmCaptures = 0;
  var withoutPicture = 0;
  for (final c in session.captures) {
    final label = c.label;
    // Pulled darts leave a hole where darts were: not a throw.
    if (label == null || label.removal) {
      captures.add(c);
      continue;
    }
    final beforeJpeg = picture(c.frameBefore);
    final afterJpeg = picture(c.frameAfter);
    if (beforeJpeg == null || afterJpeg == null) {
      withoutPicture++;
      captures.add(_withPredictions(c, const [], label));
      continue;
    }
    final detector = detectors.putIfAbsent(
      c.crop,
      () => ClassicDetector(
        BoardView(
          calibration,
          hFovDegrees: settings.hFovDegrees,
          within: c.crop,
        ),
        config: settings,
      ),
    );
    GrayFrame load(Uint8List jpeg) => detector.view.cropOf(
      _wholeFrame(
        jpeg,
        c.crop,
        calibration.imageWidth,
        calibration.imageHeight,
      ),
    );
    final before = load(beforeJpeg);
    final after = load(afterJpeg);
    watch.start();
    final found = detector.analyze(before, after).darts.toList();
    watch.stop();
    looked++;

    // Darts that hit the floor cannot be found.
    final inBoard = [
      for (final d in label.darts)
        if (d.tip != null) d,
    ];
    if (inBoard.isEmpty) {
      falseAlarmCaptures++;
      falseAlarms += found.length;
      captures.add(_withPredictions(c, const [], label));
      continue;
    }
    // Pair every label with the nearest dart that is left.
    final predictions = <Prediction>[];
    final paired = <LabeledDart>[];
    for (final truth in inBoard) {
      if (found.isEmpty) {
        missed++;
        continue;
      }
      found.sort(
        (a, b) => a.tip
            .distanceTo(truth.tip!)
            .compareTo(b.tip.distanceTo(truth.tip!)),
      );
      // No latency: this machine is not the phone.
      predictions.add(found.removeAt(0).toPrediction());
      paired.add(truth);
    }
    falseAlarms += found.length;
    captures.add(
      _withPredictions(
        c,
        predictions,
        CaptureLabel(
          darts: [
            ...paired,
            for (final d in label.darts)
              if (!paired.contains(d)) d,
          ],
        ),
      ),
    );
  }
  final replayed = RecordingSession(session.meta, captures);
  final samples = samplesFromSession(
    RecordingSession(session.meta, [
      for (final c in captures)
        if (c.label != null && !c.label!.removal) c,
    ]),
  );
  return SessionReplay(
    session: replayed,
    report: EvaluationReport.of(samples, missed: missed),
    samples: samples,
    falseAlarms: falseAlarms,
    falseAlarmCaptures: falseAlarmCaptures,
    withoutPicture: withoutPicture,
    millis: looked == 0 ? 0 : watch.elapsedMicroseconds / 1000 / looked,
  );
}

Capture _withPredictions(
  Capture c,
  List<Prediction> predictions,
  CaptureLabel label,
) => Capture(
  id: c.id,
  timestamp: c.timestamp,
  trigger: c.trigger,
  crop: c.crop,
  sequence: c.sequence,
  motionMillis: c.motionMillis,
  longMotion: c.longMotion,
  predictions: predictions,
  label: label,
);

/// Decodes a stored picture to gray and puts it back in its place in the
/// frame; the rest stays black.
GrayFrame _wholeFrame(Uint8List jpeg, CropRect crop, int width, int height) {
  final picture = img.decodeJpg(jpeg);
  if (picture == null ||
      picture.width != crop.width ||
      picture.height != crop.height) {
    throw const FormatException('Bild fehlt oder passt nicht zum Ausschnitt');
  }
  final out = Uint8List(width * height);
  for (final p in picture) {
    out[(crop.y + p.y) * width + crop.x + p.x] =
        (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round().clamp(0, 255);
  }
  return GrayFrame(width: width, height: height, bytes: out);
}
