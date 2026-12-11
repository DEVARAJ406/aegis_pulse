import 'dart:convert';

import 'package:flutter/services.dart';

import 'feature_vector.dart';

class IntruderProfile {
  final String id;
  final String label;
  final String description;
  final List<BehavioralFeatureVector> samples;

  const IntruderProfile({
    required this.id,
    required this.label,
    required this.description,
    required this.samples,
  });
}

class ThresholdEvaluationPoint {
  final double thresholdPercent;
  final double farPercent;
  final double frrPercent;

  const ThresholdEvaluationPoint({
    required this.thresholdPercent,
    required this.farPercent,
    required this.frrPercent,
  });
}

class BenchmarkDataset {
  final List<double> defaultCentroid;
  final List<double> defaultStdDev;
  final List<BehavioralFeatureVector> ownerVerificationSamples;
  final List<IntruderProfile> intruderProfiles;
  final List<BehavioralFeatureVector> fatigueDriftSequence;

  const BenchmarkDataset({
    required this.defaultCentroid,
    required this.defaultStdDev,
    required this.ownerVerificationSamples,
    required this.intruderProfiles,
    required this.fatigueDriftSequence,
  });

  static BenchmarkDataset fallback() {
    const centroid = [
      0.38, 0.24, 0.34, 0.27, 0.44, 0.14,
      0.35, 0.46, 0.41, 0.36, 0.22, 0.40,
    ];
    const stdDev = [
      0.09, 0.08, 0.10, 0.09, 0.10, 0.07,
      0.09, 0.11, 0.11, 0.10, 0.08, 0.11,
    ];
    return BenchmarkDataset(
      defaultCentroid: centroid,
      defaultStdDev: stdDev,
      ownerVerificationSamples: [
        BehavioralFeatureVector(values: centroid, source: 'fallback'),
        BehavioralFeatureVector(
          values: [0.40, 0.25, 0.36, 0.28, 0.43, 0.15, 0.36, 0.48, 0.42, 0.37, 0.23, 0.41],
          source: 'fallback',
        ),
      ],
      intruderProfiles: [
        IntruderProfile(
          id: 'fast_typist',
          label: 'Fast Typist Attacker',
          description: 'High WPM cadence and short dwell/flight timing.',
          samples: [
            BehavioralFeatureVector(
              values: [0.12, 0.08, 0.11, 0.09, 0.89, 0.04, 0.14, 0.29, 0.84, 0.81, 0.11, 0.14],
              source: 'synthetic_intruder',
            ),
            BehavioralFeatureVector(
              values: [0.14, 0.09, 0.10, 0.08, 0.92, 0.03, 0.13, 0.31, 0.87, 0.85, 0.10, 0.12],
              source: 'synthetic_intruder',
            ),
            BehavioralFeatureVector(
              values: [0.11, 0.07, 0.12, 0.10, 0.88, 0.05, 0.15, 0.28, 0.82, 0.79, 0.12, 0.15],
              source: 'synthetic_intruder',
            ),
          ],
        ),
        IntruderProfile(
          id: 'heavy_swiper',
          label: 'Heavy Swiper Attacker',
          description: 'Heavy pressure, slow taps, aggressive swipe curves.',
          samples: [
            BehavioralFeatureVector(
              values: [0.74, 0.58, 0.69, 0.61, 0.22, 0.41, 0.79, 0.91, 0.92, 0.94, 0.78, 0.21],
              source: 'synthetic_intruder',
            ),
            BehavioralFeatureVector(
              values: [0.77, 0.62, 0.72, 0.64, 0.20, 0.44, 0.82, 0.89, 0.90, 0.91, 0.81, 0.19],
              source: 'synthetic_intruder',
            ),
            BehavioralFeatureVector(
              values: [0.72, 0.55, 0.68, 0.59, 0.24, 0.39, 0.76, 0.93, 0.94, 0.95, 0.76, 0.22],
              source: 'synthetic_intruder',
            ),
          ],
        ),
        IntruderProfile(
          id: 'erratic_tapper',
          label: 'Erratic Tapper (Snatch & Run)',
          description: 'High variance in timing and jagged trajectories.',
          samples: [
            BehavioralFeatureVector(
              values: [0.61, 0.83, 0.76, 0.88, 0.28, 0.79, 0.66, 0.74, 0.77, 0.86, 0.91, 0.73],
              source: 'synthetic_intruder',
            ),
            BehavioralFeatureVector(
              values: [0.59, 0.86, 0.79, 0.91, 0.25, 0.82, 0.69, 0.77, 0.79, 0.89, 0.93, 0.76],
              source: 'synthetic_intruder',
            ),
            BehavioralFeatureVector(
              values: [0.63, 0.81, 0.74, 0.85, 0.30, 0.75, 0.64, 0.72, 0.75, 0.84, 0.89, 0.71],
              source: 'synthetic_intruder',
            ),
          ],
        ),
      ],
      fatigueDriftSequence: [
        BehavioralFeatureVector(
          values: [0.41, 0.27, 0.38, 0.30, 0.40, 0.17, 0.38, 0.48, 0.38, 0.34, 0.25, 0.44],
          source: 'fatigue_drift',
        ),
        BehavioralFeatureVector(
          values: [0.46, 0.31, 0.44, 0.35, 0.35, 0.20, 0.42, 0.50, 0.34, 0.30, 0.29, 0.49],
          source: 'fatigue_drift',
        ),
        BehavioralFeatureVector(
          values: [0.49, 0.33, 0.48, 0.37, 0.32, 0.22, 0.45, 0.51, 0.33, 0.29, 0.31, 0.52],
          source: 'fatigue_drift',
        ),
      ],
    );
  }

  static Future<BenchmarkDataset> loadFromAssets() async {
    try {
      final raw = await rootBundle.loadString('assets/datasets/benchmark_profiles.json');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final baseline = decoded['ownerBaseline'] as Map<String, dynamic>;
      final centroid = (baseline['centroid'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList();
      final stdDev = (baseline['stdDev'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList();
      final verif = (baseline['verificationSamples'] as List<dynamic>)
          .map((s) => BehavioralFeatureVector.fromJsonList(s as List<dynamic>, source: 'owner_benchmark'))
          .toList();
      final intruders = (decoded['intruderProfiles'] as List<dynamic>).map((entry) {
        final map = entry as Map<String, dynamic>;
        final samples = (map['samples'] as List<dynamic>)
            .map((s) => BehavioralFeatureVector.fromJsonList(s as List<dynamic>, source: 'intruder_${map['id']}'))
            .toList();
        return IntruderProfile(
          id: map['id'] as String,
          label: map['label'] as String,
          description: map['description'] as String,
          samples: samples,
        );
      }).toList();
      final fatigue = (decoded['fatigueDriftSequence'] as List<dynamic>)
          .map((s) => BehavioralFeatureVector.fromJsonList(s as List<dynamic>, source: 'fatigue_drift'))
          .toList();

      return BenchmarkDataset(
        defaultCentroid: centroid,
        defaultStdDev: stdDev,
        ownerVerificationSamples: verif,
        intruderProfiles: intruders,
        fatigueDriftSequence: fatigue,
      );
    } catch (_) {
      return BenchmarkDataset.fallback();
    }
  }
}
