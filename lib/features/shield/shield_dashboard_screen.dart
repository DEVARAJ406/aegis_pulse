import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/security/session_guard.dart';
import '../../core/theme/aegis_theme.dart';

class ShieldDashboardScreen extends StatelessWidget {
  const ShieldDashboardScreen({super.key});

  Future<void> _showProminentDisclosure({
    required BuildContext context,
    required String title,
    required String body,
    required VoidCallback onConfirm,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AegisColors.surface,
        title: Row(
          children: [
            const Icon(Icons.privacy_tip_outlined, color: AegisColors.cyan),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 17))),
          ],
        ),
        content: Text(body, style: const TextStyle(color: AegisColors.textSecondary, height: 1.4)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not Now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AegisColors.cyan,
              foregroundColor: Colors.black,
            ),
            child: const Text('Agree & Open Settings'),
          ),
        ],
      ),
    );
    if (confirmed == true) onConfirm();
  }

  @override
  Widget build(BuildContext context) {
    final guard = context.watch<SessionGuard>();
    final health = guard.permissionHealth;
    final stateColor = AegisTheme.colorForState(guard.state, guard.trustScore);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                SizedBox(
                  width: 170,
                  height: 170,
                  child: CustomPaint(
                    painter: _TrustGaugePainter(
                      score: guard.trustScore,
                      color: stateColor,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${guard.trustScore.toStringAsFixed(0)}%',
                            style: TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              color: stateColor,
                            ),
                          ),
                          Text(
                            guard.state.displayName,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AegisColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  guard.continualLearningFrozen
                      ? 'Continual Learning: FROZEN (Profile Protected)'
                      : 'Continual Learning: Active (alpha = 0.05)',
                  style: TextStyle(
                    fontSize: 12,
                    color: guard.continualLearningFrozen ? AegisColors.violet : AegisColors.emerald,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  value: guard.nativeShieldEnabled,
                  onChanged: (v) => guard.toggleNativeShield(v),
                  title: const Text(
                    'OS Background App Guard',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Runs foreground service + overlay lock over guarded third-party apps',
                    style: TextStyle(fontSize: 12),
                  ),
                  activeThumbColor: AegisColors.cyan,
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
                const Text(
                  'Quick Security Mode Switcher',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: guard.lockManually,
                        icon: const Icon(Icons.lock_outline, size: 18),
                        label: const Text('Lock Now'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => guard.enterTrustedGuestMode(
                          durationMinutes: guard.guestDurationMinutes,
                        ),
                        icon: const Icon(Icons.person_outline, size: 18),
                        label: const Text('Guest Mode'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: guard.enterEmergencyMode,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AegisColors.crimson,
                      side: const BorderSide(color: AegisColors.crimson),
                    ),
                    icon: const Icon(Icons.emergency_outlined, size: 18),
                    label: const Text('Activate Emergency Sandbox'),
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Play Store Permission Health',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    Text(
                      '${health.grantedCount}/5 Granted',
                      style: TextStyle(
                        color: health.isFullyOperational ? AegisColors.emerald : AegisColors.amber,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Required only when guarding third-party apps (WhatsApp, GPay, Gallery). Prominent disclosures comply with Google Play policy.',
                  style: TextStyle(fontSize: 12, color: AegisColors.textSecondary),
                ),
                const SizedBox(height: 12),
                _PermissionTile(
                  title: 'Usage Access (App Monitor)',
                  subtitle: 'Detects when a guarded app enters foreground',
                  granted: health.usageAccess,
                  onTap: () => _showProminentDisclosure(
                    context: context,
                    title: 'Usage Access Disclosure',
                    body:
                        'AegisPulse uses Android UsageStats locally on-device solely to identify which protected app is currently open so it can engage the behavioral shield. No usage history leaves your phone.',
                    onConfirm: guard.nativeBridge.requestUsageAccessSettings,
                  ),
                ),
                _PermissionTile(
                  title: 'Display Over Other Apps',
                  subtitle: 'Renders instant Step-Up Lock shield over snatched apps',
                  granted: health.overlayAccess,
                  onTap: () => _showProminentDisclosure(
                    context: context,
                    title: 'System Overlay Disclosure',
                    body:
                        'AegisPulse requires Display Over Other Apps permission to place an immediate Step-Up Lock screen directly over guarded apps if your Trust Score drops below 45%.',
                    onConfirm: guard.nativeBridge.requestOverlayPermission,
                  ),
                ),
                _PermissionTile(
                  title: 'Accessibility Service (Timing Only)',
                  subtitle: 'Measures anonymous keystroke & scroll speed across apps',
                  granted: health.accessibilityService,
                  onTap: () => _showProminentDisclosure(
                    context: context,
                    title: 'Accessibility API Prominent Disclosure',
                    body:
                        'AegisPulse uses the Android Accessibility API solely to measure anonymous typing rhythm, tap duration, and scroll velocity across guarded apps to detect unauthorized device snatching.\n\nNo text, passwords, messages, or screen content are ever read, stored, or transmitted.',
                    onConfirm: guard.nativeBridge.requestAccessibilitySettings,
                  ),
                ),
                _PermissionTile(
                  title: 'Battery Optimization Exemption',
                  subtitle: 'Prevents OEM background killers from stopping the shield',
                  granted: health.batteryOptimizationExempt,
                  onTap: guard.nativeBridge.requestBatteryOptimizationExemption,
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: guard.refreshAppsAndPermissions,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Re-check Permissions'),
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

class _PermissionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool granted;
  final VoidCallback onTap;

  const _PermissionTile({
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        granted ? Icons.check_circle : Icons.radio_button_unchecked,
        color: granted ? AegisColors.emerald : AegisColors.amber,
      ),
      title: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 11, color: AegisColors.textSecondary)),
      trailing: TextButton(
        onPressed: onTap,
        child: Text(granted ? 'Granted' : 'Enable'),
      ),
    );
  }
}

class _TrustGaugePainter extends CustomPainter {
  final double score;
  final Color color;

  _TrustGaugePainter({required this.score, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 10;
    const startAngle = -math.pi * 0.75;
    const totalSweep = math.pi * 1.5;

    final trackPaint = Paint()
      ..color = AegisColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;

    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(rect, startAngle, totalSweep, false, trackPaint);
    canvas.drawArc(
      rect,
      startAngle,
      totalSweep * (score / 100.0).clamp(0.0, 1.0),
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _TrustGaugePainter oldDelegate) =>
      oldDelegate.score != score || oldDelegate.color != color;
}
