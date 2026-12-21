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
  }) => VisionConfig(
    motionWidth: motionWidth ?? this.motionWidth,
    minDiffThreshold: minDiffThreshold ?? this.minDiffThreshold,
    noiseFactor: noiseFactor ?? this.noiseFactor,
    thresholdWindowMicros: thresholdWindowMicros ?? this.thresholdWindowMicros,
    motionFraction: motionFraction ?? this.motionFraction,
    settleMicros: settleMicros ?? this.settleMicros,
    longMotionMicros: longMotionMicros ?? this.longMotionMicros,
    sequenceMicros: sequenceMicros ?? this.sequenceMicros,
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
      other.sequenceMicros == sequenceMicros;

  @override
  int get hashCode => Object.hash(
    motionWidth,
    minDiffThreshold,
    noiseFactor,
    thresholdWindowMicros,
    motionFraction,
    settleMicros,
    longMotionMicros,
    sequenceMicros,
  );
}
