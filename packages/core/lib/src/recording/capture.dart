import '../board/dart_field.dart';
import '../vision/image_point.dart';
import 'crop_rect.dart';

/// What started a capture.
enum CaptureTrigger {
  /// The picture settled after motion on the board.
  motion,

  /// The "capture throw" button.
  manual,
}

/// A detector's guess for one dart (from M6 on).
class Prediction {
  /// Creates a prediction.
  const Prediction({
    required this.method,
    required this.field,
    this.tip,
    this.confidence,
    this.latencyMs,
  });

  /// Restores a prediction from [toJson].
  factory Prediction.fromJson(Map<String, Object?> json) => Prediction(
    method: json['method']! as String,
    field: DartField.parse(json['field']! as String),
    tip: _point(json['tipPx']),
    confidence: (json['confidence'] as num?)?.toDouble(),
    latencyMs: (json['latencyMs'] as num?)?.toInt(),
  );

  /// `classic`, `ml` or `combined`.
  final String method;

  /// Predicted field.
  final DartField field;

  /// Predicted tip in frame pixels (sensor orientation, whole frame).
  final ImagePoint? tip;

  /// Confidence 0–1.
  final double? confidence;

  /// Time from the end of the motion to the result.
  final int? latencyMs;

  /// JSON representation (spec section M5).
  Map<String, Object?> toJson() => {
    'method': method,
    'tipPx': tip == null ? null : [tip!.x, tip!.y],
    'field': field.label,
    'confidence': confidence,
    'latencyMs': latencyMs,
  };
}

/// One dart as labelled by hand.
class LabeledDart {
  /// Creates a label.
  const LabeledDart({
    required this.field,
    this.tip,
    this.fieldCorrected = false,
  });

  /// Restores a label from [toJson].
  factory LabeledDart.fromJson(Map<String, Object?> json) => LabeledDart(
    field: DartField.parse(json['field']! as String),
    tip: _point(json['tipPx']),
    fieldCorrected: json['fieldCorrected'] == true,
  );

  /// The field the dart scored.
  final DartField field;

  /// Exact tip in frame pixels (sensor orientation, whole frame); `null`
  /// for a miss or bounce-out without a visible tip.
  final ImagePoint? tip;

  /// Whether the field was changed by hand after the calibration computed
  /// it from [tip] (a hint that the calibration or the tap was off).
  final bool fieldCorrected;

  /// JSON representation.
  Map<String, Object?> toJson() => {
    'field': field.label,
    'tipPx': tip == null ? null : [tip!.x, tip!.y],
    'fieldCorrected': fieldCorrected,
  };
}

/// What the user saw in a capture.
class CaptureLabel {
  /// Creates a label: the new [darts], or [removal] when darts were pulled.
  /// No darts and no removal means nothing changed (false alarm).
  const CaptureLabel({this.darts = const [], this.removal = false});

  /// Restores a label from [toJson].
  factory CaptureLabel.fromJson(Map<String, Object?> json) => CaptureLabel(
    darts: [
      for (final d in json['darts']! as List<Object?>)
        LabeledDart.fromJson(d! as Map<String, Object?>),
    ],
    removal: json['removal'] == true,
  );

  /// New darts in the after picture.
  final List<LabeledDart> darts;

  /// Darts were pulled out.
  final bool removal;

  /// Nothing new (false alarm).
  bool get isEmpty => darts.isEmpty && !removal;

  /// JSON representation.
  Map<String, Object?> toJson() => {
    'darts': [for (final d in darts) d.toJson()],
    'removal': removal,
  };
}

/// One recorded change: the picture before and after, optionally a short
/// gray sequence, and later the label and predictions.
class Capture {
  /// Creates a capture.
  const Capture({
    required this.id,
    required this.timestamp,
    required this.trigger,
    required this.crop,
    this.sequence,
    this.motionMillis,
    this.longMotion = false,
    this.predictions = const [],
    this.label,
  });

  /// Restores a capture from [toJson].
  factory Capture.fromJson(Map<String, Object?> json) => Capture(
    id: (json['id']! as num).toInt(),
    timestamp: DateTime.parse(json['timestamp']! as String),
    trigger: CaptureTrigger.values.byName(json['trigger']! as String),
    crop: CropRect.fromJson(json['crop']! as List<Object?>),
    sequence: json['sequence'] as String?,
    motionMillis: (json['motionMs'] as num?)?.toInt(),
    longMotion: json['longMotion'] == true,
    predictions: [
      for (final p in (json['predictions'] as List<Object?>?) ?? const [])
        Prediction.fromJson(p! as Map<String, Object?>),
    ],
    label: json['label'] == null
        ? null
        : CaptureLabel.fromJson(json['label']! as Map<String, Object?>),
  );

  /// Running number within the session.
  final int id;

  /// When the after picture was taken (UTC).
  final DateTime timestamp;

  /// What started the capture.
  final CaptureTrigger trigger;

  /// The part of the frame stored in the pictures (around the board).
  final CropRect crop;

  /// Folder of the gray sequence, if one was kept.
  final String? sequence;

  /// How long the motion lasted.
  final int? motionMillis;

  /// The motion was long (hand, pulling darts).
  final bool longMotion;

  /// Detector results, one per dart (from M6 on).
  final List<Prediction> predictions;

  /// The label, once given.
  final CaptureLabel? label;

  /// File name stem shared by the pictures, e.g. `000123`.
  String get stem => id.toString().padLeft(6, '0');

  /// Path of the picture before the change.
  String get frameBefore => 'frames/${stem}_before.jpg';

  /// Path of the picture after the change.
  String get frameAfter => 'frames/${stem}_after.jpg';

  /// A copy with a new label.
  Capture withLabel(CaptureLabel? label) => Capture(
    id: id,
    timestamp: timestamp,
    trigger: trigger,
    crop: crop,
    sequence: sequence,
    motionMillis: motionMillis,
    longMotion: longMotion,
    predictions: predictions,
    label: label,
  );

  /// JSON representation.
  Map<String, Object?> toJson() => {
    'id': id,
    'timestamp': timestamp.toUtc().toIso8601String(),
    'trigger': trigger.name,
    'crop': crop.toJson(),
    'frameBefore': frameBefore,
    'frameAfter': frameAfter,
    if (sequence != null) 'sequence': sequence,
    if (motionMillis != null) 'motionMs': motionMillis,
    if (longMotion) 'longMotion': true,
    if (predictions.isNotEmpty)
      'predictions': [for (final p in predictions) p.toJson()],
    'label': label?.toJson(),
  };
}

ImagePoint? _point(Object? json) {
  if (json == null) return null;
  final l = json as List<Object?>;
  return ImagePoint((l[0]! as num).toDouble(), (l[1]! as num).toDouble());
}
