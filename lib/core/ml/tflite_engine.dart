import 'dart:math' as math;

import 'package:tflite_flutter/tflite_flutter.dart';

import 'benchmark_dataset.dart';
import 'feature_vector.dart';

class TrustInferenceResult {
  final double rawScorePercent;
  final double smoothedScorePercent;
  final double keystrokeMatchPercent;
  final double touchMatchPercent;
  final double inferenceLatencyMs;
  final bool usedTfliteModel;

  const TrustInferenceResult({
    required this.rawScorePercent,
    required this.smoothedScorePercent,
    required this.keystrokeMatchPercent,
    required this.touchMatchPercent,
    required this.inferenceLatencyMs,
    required this.usedTfliteModel,
  });
}

/// On-device TensorFlow Lite + Zero-Drift Mahalanobis/Cosine trust scorer.
///
/// Always degrades gracefully to the calibrated statistical behavioral scorer
/// if the `.tflite` asset is absent or running in a non-FFI test environment.
class AegisTfliteEngine {
  static const String modelAssetPath = 'assets/models/aegispulse_trust_model.tflite';

  Interpreter? _interpreter;
  bool _tfliteReady = false;

  late List<double> _ownerCentroid;
  late List<double> _ownerStdDev;
  double _emaScore = 90.0;
  bool _hasCustomOwnerProfile = false;
  int _continualUpdatesCount = 0;

  AegisTfliteEngine({
    List<double>? initialCentroid,
    List<double>? initialStdDev,
  }) {
    final fb = BenchmarkDataset.fallback();
    _ownerCentroid = List<double>.from(initialCentroid ?? fb.defaultCentroid);
    _ownerStdDev = List<double>.from(initialStdDev ?? fb.defaultStdDev);
  }

  bool get isTfliteReady => _tfliteReady;
  bool get hasCustomOwnerProfile => _hasCustomOwnerProfile;
  int get continualUpdatesCount => _continualUpdatesCount;
  List<double> get ownerCentroid => List<double>.unmodifiable(_ownerCentroid);
  List<double> get ownerStdDev => List<double>.unmodifiable(_ownerStdDev);
  double get currentSmoothedScore => _emaScore;

  Future<void> initialize({bool tryLoadTflite = true}) async {
    if (!tryLoadTflite) return;
    try {
      final options = InterpreterOptions()..threads = 2;
      final interpreter = await Interpreter.fromAsset(modelAssetPath, options: options);
      final inShape = interpreter.getInputTensor(0).shape;
      final outShape = interpreter.getOutputTensor(0).shape;
      if (inShape.length == 2 &&
          inShape[1] == BehavioralFeatureVector.dimensions &&
          outShape.length == 2 &&
          outShape[1] == 1) {
        _interpreter = interpreter;
        _tfliteReady = true;
      } else {
        interpreter.close();
      }
    } catch (_) {
      // Safe fallback on unit-test hosts or before model compilation
      _tfliteReady = false;
    }
  }

  void loadOwnerProfile({
    required List<double> centroid,
    required List<double> stdDev,
    bool isCustomProfile = true,
  }) {
    if (centroid.length == BehavioralFeatureVector.dimensions) {
      _ownerCentroid = List<double>.from(centroid);
    }
    if (stdDev.length == BehavioralFeatureVector.dimensions) {
      _ownerStdDev = stdDev.map((s) => math.max(s, 0.05)).toList();
    }
    _hasCustomOwnerProfile = isCustomProfile;
  }

  /// Fits owner centroid and per-feature standard deviation from calibration windows.
  void enrollFromWindows(List<BehavioralFeatureVector> windows) {
    if (windows.isEmpty) return;
    final n = windows.length;
    final mean = List<double>.filled(BehavioralFeatureVector.dimensions, 0.0);
    for (final w in windows) {
      for (var i = 0; i < BehavioralFeatureVector.dimensions; i++) {
        mean[i] += w.values[i];
      }
    }
    for (var i = 0; i < BehavioralFeatureVector.dimensions; i++) {
      mean[i] /= n;
    }

    final variance = List<double>.filled(BehavioralFeatureVector.dimensions, 0.0);
    for (final w in windows) {
      for (var i = 0; i < BehavioralFeatureVector.dimensions; i++) {
        final diff = w.values[i] - mean[i];
        variance[i] += diff * diff;
      }
    }
    final std = List<double>.generate(BehavioralFeatureVector.dimensions, (i) {
      final s = math.sqrt(variance[i] / math.max(1, n - 1));
      return s.clamp(0.06, 0.28).toDouble();
    });

    _ownerCentroid = mean;
    _ownerStdDev = std;
    _hasCustomOwnerProfile = true;
    _emaScore = 92.0;
  }

  void resetEma([double value = 90.0]) {
    _emaScore = value.clamp(0.0, 100.0).toDouble();
  }

  /// Evaluates a behavioral window and returns fused Trust Score + modality breakdowns.
  TrustInferenceResult evaluate(
    BehavioralFeatureVector vector, {
    double emaAlpha = 0.45,
    bool updateEma = true,
  }) {
    final sw = Stopwatch()..start();

    final keystrokeScore = _sliceSimilarityPercent(vector.values, 0, 6);
    final touchScore = _sliceSimilarityPercent(vector.values, 6, 12);

    // Combine active modalities cleanly so pure typing or pure scrolling isn't penalized
    double statisticalScore;
    if (vector.hasKeystrokeActivity && vector.hasTouchActivity) {
      statisticalScore = 0.52 * keystrokeScore + 0.48 * touchScore;
    } else if (vector.hasKeystrokeActivity) {
      statisticalScore = 0.78 * keystrokeScore + 0.22 * touchScore;
    } else {
      statisticalScore = 0.20 * keystrokeScore + 0.80 * touchScore;
    }

    // Cosine alignment bonus/penalty catches proportional shape mismatch
    final cosSim = vector.cosineSimilarity(_ownerCentroid) * 100.0;
    final calibratedStat = (0.75 * statisticalScore + 0.25 * cosSim).clamp(0.0, 100.0);

    var usedTflite = false;
    double rawScore = calibratedStat;

    if (_tfliteReady && _interpreter != null) {
      try {
        final input = [vector.values];
        final output = [
          [0.0],
        ];
        _interpreter!.run(input, output);
        final tfliteProb = (output[0][0]).clamp(0.0, 1.0) * 100.0;
        usedTflite = true;
        // Blend neural classifier with owner-specific personalized centroid
        rawScore = _hasCustomOwnerProfile
            ? (0.30 * tfliteProb + 0.70 * calibratedStat)
            : (0.65 * tfliteProb + 0.35 * calibratedStat);
      } catch (_) {
        rawScore = calibratedStat;
      }
    }

    final smoothed = updateEma
        ? ((emaAlpha * rawScore) + ((1.0 - emaAlpha) * _emaScore)).clamp(0.0, 100.0)
        : rawScore;
    if (updateEma) {
      _emaScore = smoothed;
    }

    sw.stop();
    final latencyMs = math.max(0.4, sw.elapsedMicroseconds / 1000.0);

    return TrustInferenceResult(
      rawScorePercent: rawScore.clamp(0.0, 100.0),
      smoothedScorePercent: smoothed,
      keystrokeMatchPercent: keystrokeScore,
      touchMatchPercent: touchScore,
      inferenceLatencyMs: latencyMs,
      usedTfliteModel: usedTflite,
    );
  }

  /// Controlled Continual Learning: slowly shifts owner centroid toward verified sample.
  void adaptCentroid(BehavioralFeatureVector verifiedSample, {double alpha = 0.05}) {
    final clampedAlpha = alpha.clamp(0.01, 0.25);
    for (var i = 0; i < BehavioralFeatureVector.dimensions; i++) {
      _ownerCentroid[i] =
          ((1.0 - clampedAlpha) * _ownerCentroid[i] + clampedAlpha * verifiedSample.values[i])
              .clamp(0.0, 1.0);
    }
    _continualUpdatesCount++;
  }

  /// Evaluates FAR / FRR sweep across thresholds on benchmark samples for Viva Lab.
  List<ThresholdEvaluationPoint> evaluateRocCurve(BenchmarkDataset dataset) {
    final ownerScores = dataset.ownerVerificationSamples
        .map((s) => evaluate(s, updateEma: false).rawScorePercent)
        .toList();
    final intruderSamples = dataset.intruderProfiles.expand((p) => p.samples).toList();
    final intruderScores = intruderSamples
        .map((s) => evaluate(s, updateEma: false).rawScorePercent)
        .toList();

    final points = <ThresholdEvaluationPoint>[];
    for (var t = 15; t <= 90; t += 5) {
      final threshold = t.toDouble();
      final falseAccepts = intruderScores.where((s) => s >= threshold).length;
      final falseRejects = ownerScores.where((s) => s < threshold).length;
      final far = intruderScores.isEmpty ? 0.0 : (falseAccepts / intruderScores.length) * 100.0;
      final frr = ownerScores.isEmpty ? 0.0 : (falseRejects / ownerScores.length) * 100.0;
      points.add(ThresholdEvaluationPoint(
        thresholdPercent: threshold,
        farPercent: far,
        frrPercent: frr,
      ));
    }
    return points;
  }

  double _sliceSimilarityPercent(List<double> sample, int start, int end) {
    var zSqSum = 0.0;
    final count = end - start;
    for (var i = start; i < end; i++) {
      final sigma = math.max(_ownerStdDev[i], 0.06);
      final z = (sample[i] - _ownerCentroid[i]) / sigma;
      zSqSum += z * z;
    }
    final rmsZ = math.sqrt(zSqSum / count);
    // Calibrated exponential decay: rmsZ ~ 0.6 -> ~91%, rmsZ ~ 1.5 -> ~64%, rmsZ ~ 3.0 -> ~24%
    final similarity = math.exp(-0.20 * rmsZ * rmsZ) * 100.0;
    return similarity.clamp(0.0, 100.0).toDouble();
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }
}
