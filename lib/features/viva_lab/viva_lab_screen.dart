import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/ml/feature_vector.dart';
import '../../core/security/session_guard.dart';
import '../../core/theme/aegis_theme.dart';

class VivaLabScreen extends StatefulWidget {
  const VivaLabScreen({super.key});

  @override
  State<VivaLabScreen> createState() => _VivaLabScreenState();
}

class _VivaLabScreenState extends State<VivaLabScreen> {
  int _fatigueStep = 0;

  @override
  Widget build(BuildContext context) {
    final guard = context.watch<SessionGuard>();
    final rocPoints = guard.computeLiveRocCurve();

    // Compute approximate Equal Error Rate (EER) point
    var eerPoint = rocPoints.first;
    var bestDiff = 999.0;
    for (final pt in rocPoints) {
      final diff = (pt.farPercent - pt.frrPercent).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        eerPoint = pt;
      }
    }
    final eerEstimate = (eerPoint.farPercent + eerPoint.frrPercent) / 2.0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Research Evaluation & Viva Lab',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          'Benchmark FAR / FRR / EER offline against CMU & HMOG synthetic profiles and demonstrate Snatch Threat vs Fatigue Drift.',
          style: TextStyle(fontSize: 12, color: AegisColors.textSecondary),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('FAR vs FRR Threshold Curve', style: TextStyle(fontWeight: FontWeight.w700)),
                    Chip(
                      label: Text(
                        'EER ≈ ${eerEstimate.toStringAsFixed(1)}% @ ${eerPoint.thresholdPercent.toStringAsFixed(0)}%',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 190,
                  child: LineChart(
                    LineChartData(
                      minY: 0,
                      maxY: 100,
                      gridData: const FlGridData(show: true),
                      titlesData: FlTitlesData(
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: 15,
                            getTitlesWidget: (v, _) => Text(
                              '${v.toInt()}%',
                              style: const TextStyle(fontSize: 10, color: AegisColors.textSecondary),
                            ),
                          ),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: rocPoints
                              .map((p) => FlSpot(p.thresholdPercent, p.farPercent))
                              .toList(),
                          isCurved: true,
                          color: AegisColors.crimson,
                          barWidth: 3,
                          dotData: const FlDotData(show: false),
                        ),
                        LineChartBarData(
                          spots: rocPoints
                              .map((p) => FlSpot(p.thresholdPercent, p.frrPercent))
                              .toList(),
                          isCurved: true,
                          color: AegisColors.cyan,
                          barWidth: 3,
                          dotData: const FlDotData(show: false),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.circle, size: 10, color: AegisColors.crimson),
                    SizedBox(width: 4),
                    Text('FAR (False Accept)', style: TextStyle(fontSize: 11)),
                    SizedBox(width: 16),
                    Icon(Icons.circle, size: 10, color: AegisColors.cyan),
                    SizedBox(width: 4),
                    Text('FRR (False Reject)', style: TextStyle(fontSize: 11)),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Live Snatch Attack Simulator', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                const Text(
                  'Injects an attacker feature vector from assets/datasets/benchmark_profiles.json to verify immediate Step-Up Lock freeze.',
                  style: TextStyle(fontSize: 12, color: AegisColors.textSecondary),
                ),
                const SizedBox(height: 12),
                for (final profile in guard.dataset.intruderProfiles)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => guard.injectIntruderProfile(profile),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AegisColors.crimson,
                          side: BorderSide(color: AegisColors.crimson.withValues(alpha: 0.6)),
                          alignment: Alignment.centerLeft,
                        ),
                        icon: const Icon(Icons.warning_amber_rounded, size: 18),
                        label: Text('Inject ${profile.label}'),
                      ),
                    ),
                  ),
                const Divider(height: 20),
                const Text('Fatigue & Drift Buffer Simulator', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      guard.simulateFatigueDriftStep(_fatigueStep);
                      setState(() {
                        _fatigueStep = (_fatigueStep + 1) % guard.dataset.fatigueDriftSequence.length;
                      });
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AegisColors.amber,
                      foregroundColor: Colors.black,
                    ),
                    icon: const Icon(Icons.trending_flat),
                    label: Text(
                      'Simulate Fatigue Drift Step (${_fatigueStep + 1}/${guard.dataset.fatigueDriftSequence.length})',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '12-D Behavioral Centroid (${guard.mlEngine.continualUpdatesCount} Continual Updates)',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: List.generate(BehavioralFeatureVector.dimensions, (i) {
                    return Chip(
                      label: Text(
                        '${BehavioralFeatureVector.featureLabels[i].split(' ').first}: ${guard.mlEngine.ownerCentroid[i].toStringAsFixed(2)}',
                        style: const TextStyle(fontSize: 10),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Encrypted Security Audit Log', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (guard.auditLogs.isEmpty)
                  const Text('No audit events recorded yet.', style: TextStyle(color: AegisColors.textSecondary))
                else
                  for (final log in guard.auditLogs.take(12))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(log.eventType, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      subtitle: Text(log.detail, style: const TextStyle(fontSize: 11, color: AegisColors.textSecondary)),
                      trailing: Text(
                        '${DateFormat('HH:mm:ss').format(log.createdAt)}\n${log.trustScore.toStringAsFixed(0)}%',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 10, color: AegisColors.cyan),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
