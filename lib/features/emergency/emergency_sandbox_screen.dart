import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/security/session_guard.dart';
import '../../core/theme/aegis_theme.dart';

class EmergencySandboxScreen extends StatefulWidget {
  const EmergencySandboxScreen({super.key});

  @override
  State<EmergencySandboxScreen> createState() => _EmergencySandboxScreenState();
}

class _EmergencySandboxScreenState extends State<EmergencySandboxScreen> {
  bool _sosTriggered = false;

  @override
  Widget build(BuildContext context) {
    final guard = context.watch<SessionGuard>();
    final med = guard.medicalProfile;
    final emergencyApps = guard.installedApps
        .where((a) => guard.guardedRules[a.packageName]?.isEmergencyWhitelisted ?? false)
        .toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1F0E14),
        title: const Row(
          children: [
            Icon(Icons.emergency, color: AegisColors.crimson),
            SizedBox(width: 8),
            Text('Emergency Sandbox'),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: guard.lockManually,
            icon: const Icon(Icons.lock, color: Colors.white, size: 18),
            label: const Text('Exit & Verify', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AegisColors.crimson.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AegisColors.crimson),
            ),
            child: const Text(
              'All Banking, Notes, Photos, and Secret Vaults are completely hidden & locked. Continuous AI lockouts are suspended for emergency access.',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Medical & ICE Identity Card', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  _InfoRow(label: 'Blood Group', value: med.bloodGroup),
                  _InfoRow(label: 'Allergies / Conditions', value: med.allergies),
                  _InfoRow(label: 'ICE Contact', value: '${med.emergencyContactName} (${med.emergencyContactPhone})'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => setState(() => _sosTriggered = true),
              style: FilledButton.styleFrom(
                backgroundColor: AegisColors.crimson,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              icon: const Icon(Icons.sos),
              label: Text(_sosTriggered ? 'SOS Alert Armed (Local Demo)' : 'Trigger Quick SOS Alert'),
            ),
          ),
          if (_sosTriggered) ...[
            const SizedBox(height: 10),
            Text(
              'SOS Alert prepared for ${med.emergencyContactName} (${med.emergencyContactPhone}) — 100% offline-safe simulation.',
              style: const TextStyle(color: AegisColors.amber, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 18),
          const Text('Whitelisted Emergency Apps', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (emergencyApps.isEmpty)
            const Text(
              'No whitelisted emergency apps configured. Toggle them in App Guard Manager.',
              style: TextStyle(color: AegisColors.textSecondary, fontSize: 13),
            )
          else
            for (final app in emergencyApps)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.open_in_new, color: AegisColors.emerald),
                  title: Text(app.appName),
                  subtitle: Text(app.packageName, style: const TextStyle(fontSize: 11)),
                  onTap: () => guard.nativeBridge.launchApp(app.packageName),
                ),
              ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(label, style: const TextStyle(color: AegisColors.textSecondary, fontSize: 13)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
