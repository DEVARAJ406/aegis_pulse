import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/security/session_guard.dart';
import '../../core/theme/aegis_theme.dart';

class StepUpLockOverlay extends StatefulWidget {
  const StepUpLockOverlay({super.key});

  @override
  State<StepUpLockOverlay> createState() => _StepUpLockOverlayState();
}

class _StepUpLockOverlayState extends State<StepUpLockOverlay> {
  final TextEditingController _pinController = TextEditingController();
  String _errorMessage = '';
  int _selectedGuestMinutes = 30;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _submitCode(SessionGuard guard) async {
    final code = _pinController.text.trim();
    if (code.isEmpty) return;

    final outcome = await guard.submitLockScreenCode(
      code,
      overrideGuestMinutes: _selectedGuestMinutes,
    );
    _pinController.clear();
    if (!mounted) return;

    setState(() {
      switch (outcome) {
        case PinCheckOutcome.unlockedOwner:
        case PinCheckOutcome.enteredEmergency:
        case PinCheckOutcome.enteredTrustedGuest:
          _errorMessage = '';
          break;
        case PinCheckOutcome.cooldownActive:
          _errorMessage =
              'Too many failed attempts. Wait ${guard.cooldownRemainingSeconds}s before retrying.';
          break;
        case PinCheckOutcome.invalidPin:
          _errorMessage =
              'Invalid code (${guard.failedAttempts}/${SessionGuard.maxFailedAttempts} attempts).';
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final guard = context.watch<SessionGuard>();
    final cooldown = guard.cooldownRemainingSeconds;

    return Positioned.fill(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          color: AegisColors.background.withValues(alpha: 0.88),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AegisColors.crimson.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.shield_outlined,
                              color: AegisColors.crimson,
                              size: 38,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Step-Up Identity Shield',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Trust score dropped to ${guard.trustScore.toStringAsFixed(0)}%. Verify Master PIN, Biometric, Emergency Code, or Trusted Guest Key.',
                            style: const TextStyle(color: AegisColors.textSecondary, fontSize: 13),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),
                          if (cooldown > 0)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: AegisColors.crimson.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AegisColors.crimson),
                              ),
                              child: Text(
                                'Retry Cooldown Active: ${cooldown}s remaining',
                                style: const TextStyle(
                                  color: AegisColors.crimson,
                                  fontWeight: FontWeight.w700,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          TextField(
                            controller: _pinController,
                            enabled: cooldown == 0,
                            obscureText: true,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 22,
                              letterSpacing: 6,
                              fontWeight: FontWeight.w700,
                            ),
                            decoration: const InputDecoration(
                              hintText: '••••',
                              labelText: 'PIN / Emergency / Trusted Key',
                            ),
                            onSubmitted: (_) => _submitCode(guard),
                          ),
                          if (_errorMessage.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              _errorMessage,
                              style: const TextStyle(color: AegisColors.crimson, fontSize: 12),
                              textAlign: TextAlign.center,
                            ),
                          ],
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              const Text(
                                'Guest Duration:',
                                style: TextStyle(fontSize: 12, color: AegisColors.textSecondary),
                              ),
                              const SizedBox(width: 8),
                              DropdownButton<int>(
                                value: _selectedGuestMinutes,
                                dropdownColor: AegisColors.surfaceElevated,
                                underline: const SizedBox.shrink(),
                                items: const [
                                  DropdownMenuItem(value: 15, child: Text('15 min')),
                                  DropdownMenuItem(value: 30, child: Text('30 min')),
                                  DropdownMenuItem(value: 60, child: Text('1 hour')),
                                  DropdownMenuItem(value: 0, child: Text('Manual')),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _selectedGuestMinutes = v);
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: cooldown == 0 ? () => _submitCode(guard) : null,
                              style: FilledButton.styleFrom(
                                backgroundColor: AegisColors.cyan,
                                foregroundColor: Colors.black,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                              ),
                              child: const Text(
                                'Verify & Unlock',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                          if (guard.biometricsEnabled) ...[
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: cooldown == 0
                                    ? () async {
                                        final ok = await guard.authenticateWithBiometrics();
                                        if (!ok && mounted) {
                                          setState(() => _errorMessage =
                                              'Biometric check cancelled or unavailable.');
                                        }
                                      }
                                    : null,
                                icon: const Icon(Icons.fingerprint),
                                label: const Text('Unlock with Fingerprint / Face'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
