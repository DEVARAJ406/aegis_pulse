import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/security/session_guard.dart';
import '../../core/theme/aegis_theme.dart';

class LiveAiHud extends StatefulWidget {
  const LiveAiHud({super.key});

  @override
  State<LiveAiHud> createState() => _LiveAiHudState();
}

class _LiveAiHudState extends State<LiveAiHud> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final guard = context.watch<SessionGuard>();
    final inf = guard.lastInference;
    final stateColor = AegisTheme.colorForState(guard.state, guard.trustScore);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (guard.isTrustedGuestMode)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AegisColors.violet.withValues(alpha: 0.22),
              border: const Border(bottom: BorderSide(color: AegisColors.violet)),
            ),
            child: Row(
              children: [
                const Icon(Icons.person_outline, color: AegisColors.violet, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Trusted Guest Mode • Continual Learning Frozen${guard.guestRemaining != null ? " (${guard.guestRemaining!.inMinutes.clamp(0, 999)}m left)" : ""}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  onPressed: guard.endTrustedGuestSession,
                  style: TextButton.styleFrom(
                    backgroundColor: AegisColors.violet,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: Size.zero,
                  ),
                  child: const Text('End & Lock', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
          ),
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AegisColors.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: stateColor.withValues(alpha: 0.55)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: stateColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Trust ${guard.trustScore.toStringAsFixed(0)}%',
                      style: TextStyle(
                        color: stateColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (guard.trustScore / 100.0).clamp(0.0, 1.0),
                          minHeight: 6,
                          backgroundColor: AegisColors.background,
                          color: stateColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: stateColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        guard.state.wireName,
                        style: TextStyle(
                          color: stateColor,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _expanded ? Icons.expand_less : Icons.expand_more,
                      size: 18,
                      color: AegisColors.textSecondary,
                    ),
                  ],
                ),
                if (_expanded) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _MetricPill(
                        label: 'Keystroke',
                        value: '${inf.keystrokeMatchPercent.toStringAsFixed(0)}%',
                        color: AegisColors.cyan,
                      ),
                      const SizedBox(width: 8),
                      _MetricPill(
                        label: 'Touch/Swipe',
                        value: '${inf.touchMatchPercent.toStringAsFixed(0)}%',
                        color: AegisColors.emerald,
                      ),
                      const SizedBox(width: 8),
                      _MetricPill(
                        label: 'Latency',
                        value: '${inf.inferenceLatencyMs.toStringAsFixed(1)} ms',
                        color: AegisColors.amber,
                      ),
                      const SizedBox(width: 8),
                      _MetricPill(
                        label: 'Engine',
                        value: inf.usedTfliteModel ? 'TFLite' : 'ZeroDrift',
                        color: AegisColors.violet,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        decoration: BoxDecoration(
          color: AegisColors.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AegisColors.border),
        ),
        child: Column(
          children: [
            Text(label, style: const TextStyle(fontSize: 10, color: AegisColors.textSecondary)),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
