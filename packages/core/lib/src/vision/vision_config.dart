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

  /// A copy with the given values replaced.
  VisionConfig copyWith({
    int? motionWidth,
    int? minDiffThreshold,
    double? noiseFactor,
    int? thresholdWindowMicros,
    double? motionFraction,
  }) => VisionConfig(
    motionWidth: motionWidth ?? this.motionWidth,
    minDiffThreshold: minDiffThreshold ?? this.minDiffThreshold,
    noiseFactor: noiseFactor ?? this.noiseFactor,
    thresholdWindowMicros: thresholdWindowMicros ?? this.thresholdWindowMicros,
    motionFraction: motionFraction ?? this.motionFraction,
  );

  /// JSON representation (stored with recordings and settings).
  Map<String, Object?> toJson() => {
    'motionWidth': motionWidth,
    'minDiffThreshold': minDiffThreshold,
    'noiseFactor': noiseFactor,
    'thresholdWindowMicros': thresholdWindowMicros,
    'motionFraction': motionFraction,
  };

  @override
  bool operator ==(Object other) =>
      other is VisionConfig &&
      other.motionWidth == motionWidth &&
      other.minDiffThreshold == minDiffThreshold &&
      other.noiseFactor == noiseFactor &&
      other.thresholdWindowMicros == thresholdWindowMicros &&
      other.motionFraction == motionFraction;

  @override
  int get hashCode => Object.hash(
    motionWidth,
    minDiffThreshold,
    noiseFactor,
    thresholdWindowMicros,
    motionFraction,
  );
}
