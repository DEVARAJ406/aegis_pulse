import 'dart:math' as math;

/// Normalized 12-dimensional behavioral feature vector captured over a 3-second window.
///
/// Features 0..5 capture Keystroke Dynamics; features 6..11 capture Touch & Gesture Dynamics.
/// Raw typed characters or text content are never stored.
class BehavioralFeatureVector {
  static const int dimensions = 12;

  static const List<String> featureLabels = [
    'Mean Dwell (ms)',
    'Dwell Std (ms)',
    'Mean Flight (ms)',
    'Flight Std (ms)',
    'WPM Cadence',
    'Backspace Ratio',
    'Tap Duration (ms)',
    'Pressure / Area',
    'Swipe Velocity',
    'Swipe Accel',
    'Angle Variance',
    'Scroll Interval',
  ];

  static const List<List<double>> defaultBounds = [
    [35.0, 260.0], // meanDwellMs
    [5.0, 95.0], // stdDwellMs
    [60.0, 520.0], // meanFlightMs
    [15.0, 220.0], // stdFlightMs
    [10.0, 110.0], // wpmCadence
    [0.0, 0.35], // backspaceRatio
    [35.0, 280.0], // meanTapDurationMs
    [0.05, 1.0], // contactPressureArea
    [80.0, 3200.0], // swipeVelocity
    [100.0, 6500.0], // swipeAcceleration
    [0.01, 1.4], // swipeAngleVariance
    [120.0, 2400.0], // scrollIntervalMs
  ];

  final List<double> values;
  final bool hasKeystrokeActivity;
  final bool hasTouchActivity;
  final DateTime timestamp;
  final String source;

  BehavioralFeatureVector({
    required List<double> values,
    this.hasKeystrokeActivity = true,
    this.hasTouchActivity = true,
    DateTime? timestamp,
    this.source = 'flutter',
  })  : values = List<double>.unmodifiable(
          values.map((v) => v.isFinite ? v.clamp(0.0, 1.0).toDouble() : 0.0),
        ),
        timestamp = timestamp ?? DateTime.now() {
    if (this.values.length != dimensions) {
      throw ArgumentError('Expected $dimensions features, got ${this.values.length}');
    }
  }

  /// Normalizes raw physical telemetry metrics into [0.0, 1.0] bounds.
  factory BehavioralFeatureVector.fromRawMetrics({
    required double meanDwellMs,
    required double stdDwellMs,
    required double meanFlightMs,
    required double stdFlightMs,
    required double wpmCadence,
    required double backspaceRatio,
    required double meanTapDurationMs,
    required double contactPressureArea,
    required double swipeVelocity,
    required double swipeAcceleration,
    required double swipeAngleVariance,
    required double scrollIntervalMs,
    bool hasKeystrokeActivity = true,
    bool hasTouchActivity = true,
    String source = 'flutter',
    List<List<double>> bounds = defaultBounds,
  }) {
    final raw = <double>[
      meanDwellMs,
      stdDwellMs,
      meanFlightMs,
      stdFlightMs,
      wpmCadence,
      backspaceRatio,
      meanTapDurationMs,
      contactPressureArea,
      swipeVelocity,
      swipeAcceleration,
      swipeAngleVariance,
      scrollIntervalMs,
    ];
    final normalized = List<double>.generate(dimensions, (i) {
      final minVal = bounds[i][0];
      final maxVal = bounds[i][1];
      if (maxVal <= minVal) return 0.5;
      return ((raw[i] - minVal) / (maxVal - minVal)).clamp(0.0, 1.0).toDouble();
    });
    return BehavioralFeatureVector(
      values: normalized,
      hasKeystrokeActivity: hasKeystrokeActivity,
      hasTouchActivity: hasTouchActivity,
      source: source,
    );
  }

  factory BehavioralFeatureVector.fromJsonList(
    List<dynamic> jsonList, {
    bool hasKeystrokeActivity = true,
    bool hasTouchActivity = true,
    String source = 'dataset',
  }) {
    final parsed = jsonList.map((e) => (e as num).toDouble()).toList();
    return BehavioralFeatureVector(
      values: parsed,
      hasKeystrokeActivity: hasKeystrokeActivity,
      hasTouchActivity: hasTouchActivity,
      source: source,
    );
  }

  List<double> get keystrokeSlice => values.sublist(0, 6);
  List<double> get touchSlice => values.sublist(6, 12);

  double euclideanDistance(List<double> other) {
    var sum = 0.0;
    for (var i = 0; i < dimensions; i++) {
      final diff = values[i] - other[i];
      sum += diff * diff;
    }
    return math.sqrt(sum);
  }

  double cosineSimilarity(List<double> other) {
    var dot = 0.0;
    var normA = 0.0;
    var normB = 0.0;
    for (var i = 0; i < dimensions; i++) {
      dot += values[i] * other[i];
      normA += values[i] * values[i];
      normB += other[i] * other[i];
    }
    final denom = math.sqrt(normA) * math.sqrt(normB);
    if (denom <= 1e-9) return 0.0;
    return (dot / denom).clamp(0.0, 1.0).toDouble();
  }
}
