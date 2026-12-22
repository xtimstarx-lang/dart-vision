/// All thresholds of the image processing in one place, so they can be
/// tuned in the app's debug screen and stored with recordings instead of
/// being scattered through the code.
class VisionConfig {
  /// Creates a configuration; the defaults are starting values that are
  /// checked against real recordings in M5/M6.
  const VisionConfig({
    this.motionWidth = 320,
    this.minDiffThreshold = 6,
    this.noiseFactor = 4,
    this.thresholdWindowMicros = 2000000,
    this.motionFraction = 0.003,
    this.settleMicros = 400000,
    this.longMotionMicros = 1500000,
    this.sequenceMicros = 2000000,
    this.hFovDegrees = 65,
    this.minChangeThreshold = 7,
    this.changeNoiseFactor = 5,
    this.shiftTolerancePx = 0.6,
    this.largeChangeFraction = 0.15,
    this.maxBlobMm2 = 9000,
    this.minDartSupport = 0.6,
    this.maxTiltDegrees = 35,
    this.minElongation = 2,
    this.minConfidence = 0.7,
    this.tipSigmaMm = 1.5,
    this.stillFrames = 4,
    this.referenceIntervalMicros = 500000,
    this.referenceWeight = 0.1,
    this.maxCameraShiftPx = 2,
    this.occludedRetryMicros = 1000000,
    this.occludedMovedMicros = 8000000,
  });

  /// Restores a configuration from [toJson]; missing keys keep defaults.
  factory VisionConfig.fromJson(Map<String, Object?> json) {
    const d = VisionConfig();
    return VisionConfig(
      motionWidth: (json['motionWidth'] as num?)?.toInt() ?? d.motionWidth,
      minDiffThreshold:
          (json['minDiffThreshold'] as num?)?.toInt() ?? d.minDiffThreshold,
      noiseFactor: (json['noiseFactor'] as num?)?.toDouble() ?? d.noiseFactor,
      thresholdWindowMicros:
          (json['thresholdWindowMicros'] as num?)?.toInt() ??
          d.thresholdWindowMicros,
      motionFraction:
          (json['motionFraction'] as num?)?.toDouble() ?? d.motionFraction,
      settleMicros: (json['settleMicros'] as num?)?.toInt() ?? d.settleMicros,
      longMotionMicros:
          (json['longMotionMicros'] as num?)?.toInt() ?? d.longMotionMicros,
      sequenceMicros:
          (json['sequenceMicros'] as num?)?.toInt() ?? d.sequenceMicros,
      hFovDegrees: (json['hFovDegrees'] as num?)?.toDouble() ?? d.hFovDegrees,
      minChangeThreshold:
          (json['minChangeThreshold'] as num?)?.toInt() ?? d.minChangeThreshold,
      changeNoiseFactor:
          (json['changeNoiseFactor'] as num?)?.toDouble() ??
          d.changeNoiseFactor,
      shiftTolerancePx:
          (json['shiftTolerancePx'] as num?)?.toDouble() ?? d.shiftTolerancePx,
      largeChangeFraction:
          (json['largeChangeFraction'] as num?)?.toDouble() ??
          d.largeChangeFraction,
      maxBlobMm2: (json['maxBlobMm2'] as num?)?.toDouble() ?? d.maxBlobMm2,
      minDartSupport:
          (json['minDartSupport'] as num?)?.toDouble() ?? d.minDartSupport,
      maxTiltDegrees:
          (json['maxTiltDegrees'] as num?)?.toDouble() ?? d.maxTiltDegrees,
      minElongation:
          (json['minElongation'] as num?)?.toDouble() ?? d.minElongation,
      minConfidence:
          (json['minConfidence'] as num?)?.toDouble() ?? d.minConfidence,
      tipSigmaMm: (json['tipSigmaMm'] as num?)?.toDouble() ?? d.tipSigmaMm,
      stillFrames: (json['stillFrames'] as num?)?.toInt() ?? d.stillFrames,
      referenceIntervalMicros:
          (json['referenceIntervalMicros'] as num?)?.toInt() ??
          d.referenceIntervalMicros,
      referenceWeight:
          (json['referenceWeight'] as num?)?.toDouble() ?? d.referenceWeight,
      maxCameraShiftPx:
          (json['maxCameraShiftPx'] as num?)?.toDouble() ?? d.maxCameraShiftPx,
      occludedRetryMicros:
          (json['occludedRetryMicros'] as num?)?.toInt() ??
          d.occludedRetryMicros,
      occludedMovedMicros:
          (json['occludedMovedMicros'] as num?)?.toInt() ??
          d.occludedMovedMicros,
    );
  }

  /// Motion is measured on frames shrunk to about this width (pixels),
  /// e.g. 1280 → 320 (factor 4). Fewer pixels, less noise, faster.
  final int motionWidth;

  /// A pixel only counts as changed if its brightness differs by more than
  /// this (0–255), however quiet the camera is.
  final int minDiffThreshold;

  /// Noise rule: threshold = [noiseFactor] × σ, where σ ≈ 1.4826 × MAD of
  /// the brightness differences (MAD = median absolute deviation).
  final double noiseFactor;

  /// The threshold follows the noise of the quiet frames of this period.
  final int thresholdWindowMicros;

  /// Share of changed pixels (0–1) from which a frame counts as "moving".
  final double motionFraction;

  /// A throw counts as finished once the picture has been still for this
  /// long (spec: 300–500 ms). Two darts thrown within this time merge.
  final int settleMicros;

  /// Motion longer than this is marked as long (a hand in the picture,
  /// darts being pulled) rather than a single dart.
  final int longMotionMicros;

  /// Length of the gray image sequence kept for recordings.
  final int sequenceMicros;

  /// Horizontal field of view of the camera in degrees; needed to tell in
  /// which image direction a dart sticks out of the board.
  final double hFovDegrees;

  /// A pixel of the still picture only counts as changed against the
  /// reference if it differs by more than this (0–255).
  final int minChangeThreshold;

  /// Noise rule for the still picture: threshold = [changeNoiseFactor] × σ.
  final double changeNoiseFactor;

  /// Shift of the picture (pixels) that must not show up as a change, e.g.
  /// when the board vibrates after a hit. Edges get a threshold that is
  /// higher by their brightness step per pixel times this value.
  final double shiftTolerancePx;

  /// Share of changed board pixels (0–1) from which the change is a person or
  /// a hand, not darts. A dart changes about 1–3 %.
  final double largeChangeFraction;

  /// A single changed area larger than this (square millimetres at board
  /// distance) is a hand or a person as well. A dart with its shadow covers
  /// up to about 3500 mm².
  final double maxBlobMm2;

  /// Share of the expected dart length that must have changed along a
  /// straight line for a dart.
  final double minDartSupport;

  /// Largest angle in the image between a dart and the expected direction of
  /// a dart that sticks straight in.
  final double maxTiltDegrees;

  /// Smallest length ÷ width of a dart (from the main axes of its pixels,
  /// after removing the perspective shortening). The spec suggests 3, but
  /// flights are wide: synthetic darts have 2.5–4.5.
  final double minElongation;

  /// Darts with less confidence (0–1) are marked as uncertain.
  final double minConfidence;

  /// Assumed standard deviation of the tip position in millimetres. Decides
  /// how close to a wire a dart counts as uncertain.
  final double tipSigmaMm;

  /// Number of quiet frames averaged into the still picture.
  final int stillFrames;

  /// While nothing moves, the reference is updated this often.
  final int referenceIntervalMicros;

  /// Weight of the new picture in the slowly moving reference (0–1).
  final double referenceWeight;

  /// If the calibration points moved by more than this many pixels, the phone
  /// was moved and has to be calibrated again.
  final double maxCameraShiftPx;

  /// While someone stands in front of the board, look again this often.
  final int occludedRetryMicros;

  /// If the picture stays very different this long, the phone was probably
  /// moved.
  final int occludedMovedMicros;

  /// A copy with the given values replaced.
  VisionConfig copyWith({
    int? motionWidth,
    int? minDiffThreshold,
    double? noiseFactor,
    int? thresholdWindowMicros,
    double? motionFraction,
    int? settleMicros,
    int? longMotionMicros,
    int? sequenceMicros,
    double? hFovDegrees,
    int? minChangeThreshold,
    double? changeNoiseFactor,
    double? shiftTolerancePx,
    double? largeChangeFraction,
    double? maxBlobMm2,
    double? minDartSupport,
    double? maxTiltDegrees,
    double? minElongation,
    double? minConfidence,
    double? tipSigmaMm,
    int? stillFrames,
    int? referenceIntervalMicros,
    double? referenceWeight,
    double? maxCameraShiftPx,
    int? occludedRetryMicros,
    int? occludedMovedMicros,
  }) => VisionConfig(
    motionWidth: motionWidth ?? this.motionWidth,
    minDiffThreshold: minDiffThreshold ?? this.minDiffThreshold,
    noiseFactor: noiseFactor ?? this.noiseFactor,
    thresholdWindowMicros: thresholdWindowMicros ?? this.thresholdWindowMicros,
    motionFraction: motionFraction ?? this.motionFraction,
    settleMicros: settleMicros ?? this.settleMicros,
    longMotionMicros: longMotionMicros ?? this.longMotionMicros,
    sequenceMicros: sequenceMicros ?? this.sequenceMicros,
    hFovDegrees: hFovDegrees ?? this.hFovDegrees,
    minChangeThreshold: minChangeThreshold ?? this.minChangeThreshold,
    changeNoiseFactor: changeNoiseFactor ?? this.changeNoiseFactor,
    shiftTolerancePx: shiftTolerancePx ?? this.shiftTolerancePx,
    largeChangeFraction: largeChangeFraction ?? this.largeChangeFraction,
    maxBlobMm2: maxBlobMm2 ?? this.maxBlobMm2,
    minDartSupport: minDartSupport ?? this.minDartSupport,
    maxTiltDegrees: maxTiltDegrees ?? this.maxTiltDegrees,
    minElongation: minElongation ?? this.minElongation,
    minConfidence: minConfidence ?? this.minConfidence,
    tipSigmaMm: tipSigmaMm ?? this.tipSigmaMm,
    stillFrames: stillFrames ?? this.stillFrames,
    referenceIntervalMicros:
        referenceIntervalMicros ?? this.referenceIntervalMicros,
    referenceWeight: referenceWeight ?? this.referenceWeight,
    maxCameraShiftPx: maxCameraShiftPx ?? this.maxCameraShiftPx,
    occludedRetryMicros: occludedRetryMicros ?? this.occludedRetryMicros,
    occludedMovedMicros: occludedMovedMicros ?? this.occludedMovedMicros,
  );

  /// JSON representation (stored with recordings and settings).
  Map<String, Object?> toJson() => {
    'motionWidth': motionWidth,
    'minDiffThreshold': minDiffThreshold,
    'noiseFactor': noiseFactor,
    'thresholdWindowMicros': thresholdWindowMicros,
    'motionFraction': motionFraction,
    'settleMicros': settleMicros,
    'longMotionMicros': longMotionMicros,
    'sequenceMicros': sequenceMicros,
    'hFovDegrees': hFovDegrees,
    'minChangeThreshold': minChangeThreshold,
    'changeNoiseFactor': changeNoiseFactor,
    'shiftTolerancePx': shiftTolerancePx,
    'largeChangeFraction': largeChangeFraction,
    'maxBlobMm2': maxBlobMm2,
    'minDartSupport': minDartSupport,
    'maxTiltDegrees': maxTiltDegrees,
    'minElongation': minElongation,
    'minConfidence': minConfidence,
    'tipSigmaMm': tipSigmaMm,
    'stillFrames': stillFrames,
    'referenceIntervalMicros': referenceIntervalMicros,
    'referenceWeight': referenceWeight,
    'maxCameraShiftPx': maxCameraShiftPx,
    'occludedRetryMicros': occludedRetryMicros,
    'occludedMovedMicros': occludedMovedMicros,
  };

  @override
  bool operator ==(Object other) =>
      other is VisionConfig &&
      other.motionWidth == motionWidth &&
      other.minDiffThreshold == minDiffThreshold &&
      other.noiseFactor == noiseFactor &&
      other.thresholdWindowMicros == thresholdWindowMicros &&
      other.motionFraction == motionFraction &&
      other.settleMicros == settleMicros &&
      other.longMotionMicros == longMotionMicros &&
      other.sequenceMicros == sequenceMicros &&
      other.hFovDegrees == hFovDegrees &&
      other.minChangeThreshold == minChangeThreshold &&
      other.changeNoiseFactor == changeNoiseFactor &&
      other.shiftTolerancePx == shiftTolerancePx &&
      other.largeChangeFraction == largeChangeFraction &&
      other.maxBlobMm2 == maxBlobMm2 &&
      other.minDartSupport == minDartSupport &&
      other.maxTiltDegrees == maxTiltDegrees &&
      other.minElongation == minElongation &&
      other.minConfidence == minConfidence &&
      other.tipSigmaMm == tipSigmaMm &&
      other.stillFrames == stillFrames &&
      other.referenceIntervalMicros == referenceIntervalMicros &&
      other.referenceWeight == referenceWeight &&
      other.maxCameraShiftPx == maxCameraShiftPx &&
      other.occludedRetryMicros == occludedRetryMicros &&
      other.occludedMovedMicros == occludedMovedMicros;

  @override
  int get hashCode => Object.hashAll([
    motionWidth,
    minDiffThreshold,
    noiseFactor,
    thresholdWindowMicros,
    motionFraction,
    settleMicros,
    longMotionMicros,
    sequenceMicros,
    hFovDegrees,
    minChangeThreshold,
    changeNoiseFactor,
    shiftTolerancePx,
    largeChangeFraction,
    maxBlobMm2,
    minDartSupport,
    maxTiltDegrees,
    minElongation,
    minConfidence,
    tipSigmaMm,
    stillFrames,
    referenceIntervalMicros,
    referenceWeight,
    maxCameraShiftPx,
    occludedRetryMicros,
    occludedMovedMicros,
  ]);
}
