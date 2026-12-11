import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ml/feature_vector.dart';
import '../../core/security/session_guard.dart';
import '../../core/storage/secure_vault_storage.dart';
import '../../core/theme/aegis_theme.dart';

class OnboardingWizardScreen extends StatefulWidget {
  const OnboardingWizardScreen({super.key});

  @override
  State<OnboardingWizardScreen> createState() => _OnboardingWizardScreenState();
}

class _OnboardingWizardScreenState extends State<OnboardingWizardScreen> {
  int _step = 0;

  // Step 1: Master Credentials
  final _pinCtrl = TextEditingController();
  final _pinConfirmCtrl = TextEditingController();
  bool _biometricsEnabled = true;

  // Step 2: Emergency Mode
  final _emergencyCodeCtrl = TextEditingController(text: '9999');
  final _iceNameCtrl = TextEditingController(text: 'Primary ICE Contact');
  final _icePhoneCtrl = TextEditingController(text: '+91 98765 43210');
  final _bloodGroupCtrl = TextEditingController(text: 'O+');
  final _allergyCtrl = TextEditingController(text: 'None reported');

  // Step 3: Trusted Person Mode
  final _trustedKeyCtrl = TextEditingController(text: '5555');
  int _guestDurationMinutes = 30;

  // Step 4: Dual-Speed Behavioral Calibration
  String _calibrationMode = 'Viva Fast Demo (2 Min)';
  final _calibrationTypingCtrl = TextEditingController();
  int _tapCount = 0;
  int _swipeCount = 0;
  final List<BehavioralFeatureVector> _capturedWindows = [];
  String _validationError = '';

  @override
  void dispose() {
    _pinCtrl.dispose();
    _pinConfirmCtrl.dispose();
    _emergencyCodeCtrl.dispose();
    _iceNameCtrl.dispose();
    _icePhoneCtrl.dispose();
    _bloodGroupCtrl.dispose();
    _allergyCtrl.dispose();
    _trustedKeyCtrl.dispose();
    _calibrationTypingCtrl.dispose();
    super.dispose();
  }

  void _captureWindowFromCollector(SessionGuard guard) {
    final vec = guard.telemetryCollector.flushNow(source: 'calibration');
    if (vec != null) {
      setState(() {
        _capturedWindows.add(vec);
      });
    }
  }

  double get _calibrationProgress {
    if (_calibrationMode != 'Viva Fast Demo (2 Min)') return 1.0;
    final typingProgress = (_calibrationTypingCtrl.text.length / 45.0).clamp(0.0, 1.0);
    final tapProgress = (_tapCount / 6.0).clamp(0.0, 1.0);
    final swipeProgress = (_swipeCount / 4.0).clamp(0.0, 1.0);
    return ((typingProgress + tapProgress + swipeProgress) / 3.0).clamp(0.0, 1.0);
  }

  void _nextStep() {
    setState(() => _validationError = '');
    if (_step == 0) {
      final pin = _pinCtrl.text.trim();
      if (pin.length < 4) {
        setState(() => _validationError = 'Master PIN must be at least 4 digits.');
        return;
      }
      if (pin != _pinConfirmCtrl.text.trim()) {
        setState(() => _validationError = 'Master PINs do not match.');
        return;
      }
    } else if (_step == 1) {
      final eCode = _emergencyCodeCtrl.text.trim();
      if (eCode.isNotEmpty && eCode == _pinCtrl.text.trim()) {
        setState(() => _validationError = 'Emergency Code must differ from Master PIN.');
        return;
      }
    } else if (_step == 2) {
      final tKey = _trustedKeyCtrl.text.trim();
      if (tKey.isNotEmpty &&
          (tKey == _pinCtrl.text.trim() || tKey == _emergencyCodeCtrl.text.trim())) {
        setState(() => _validationError = 'Trusted Key must be unique.');
        return;
      }
    }
    setState(() => _step++);
  }

  Future<void> _finishEnrollment(SessionGuard guard) async {
    _captureWindowFromCollector(guard);
    await guard.completeOnboarding(
      masterPin: _pinCtrl.text.trim(),
      emergencyCode: _emergencyCodeCtrl.text.trim(),
      trustedKey: _trustedKeyCtrl.text.trim(),
      biometricsEnabled: _biometricsEnabled,
      guestDurationMinutes: _guestDurationMinutes,
      calibrationWindows: _capturedWindows,
      calibrationMode: _calibrationMode,
      medicalProfile: EmergencyMedicalProfile(
        fullName: 'Device Owner',
        bloodGroup: _bloodGroupCtrl.text.trim(),
        allergies: _allergyCtrl.text.trim(),
        emergencyContactName: _iceNameCtrl.text.trim(),
        emergencyContactPhone: _icePhoneCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final guard = context.watch<SessionGuard>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('AegisPulse Enrollment'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (_step + 1) / 4.0,
            color: AegisColors.cyan,
            backgroundColor: AegisColors.surface,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Step ${_step + 1} of 4',
                style: const TextStyle(
                  color: AegisColors.cyan,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              if (_step == 0) _buildMasterStep(),
              if (_step == 1) _buildEmergencyStep(),
              if (_step == 2) _buildTrustedStep(),
              if (_step == 3) _buildCalibrationStep(guard),
              if (_validationError.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  _validationError,
                  style: const TextStyle(color: AegisColors.crimson, fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                children: [
                  if (_step > 0)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() {
                          _validationError = '';
                          _step--;
                        }),
                        child: const Text('Back'),
                      ),
                    ),
                  if (_step > 0) const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _step < 3
                          ? _nextStep
                          : (_calibrationProgress >= 0.99 || _calibrationMode != 'Viva Fast Demo (2 Min)')
                              ? () => _finishEnrollment(guard)
                              : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: AegisColors.cyan,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(
                        _step < 3 ? 'Continue' : 'Activate AegisPulse Shield',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMasterStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Master Identity & Biometrics',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Zero-Drift Continuous Shield protects your apps after unlock. Set a Master PIN stored locally using salted SHA-256 + AES-256 SQLCipher.',
          style: TextStyle(color: AegisColors.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _pinCtrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Master PIN (4+ digits)',
            hintText: 'e.g. 1234',
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _pinConfirmCtrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Confirm Master PIN'),
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          value: _biometricsEnabled,
          onChanged: (v) => setState(() => _biometricsEnabled = v),
          title: const Text('Enable Device Fingerprint / Face Unlock'),
          subtitle: const Text('Allows fast step-up recovery & drift adaptation'),
          contentPadding: EdgeInsets.zero,
        ),
      ],
    );
  }

  Widget _buildEmergencyStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Emergency Sandbox Mode',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Entering this code unlocks only whitelisted SOS tools & Medical ID while keeping all banking, notes, and private apps hidden.',
          style: TextStyle(color: AegisColors.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _emergencyCodeCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Emergency Secret Code'),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _bloodGroupCtrl,
                decoration: const InputDecoration(labelText: 'Blood Group'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: TextField(
                controller: _allergyCtrl,
                decoration: const InputDecoration(labelText: 'Allergies / Notes'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _iceNameCtrl,
          decoration: const InputDecoration(labelText: 'Emergency Contact Name'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _icePhoneCtrl,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Emergency Contact Phone'),
        ),
      ],
    );
  }

  Widget _buildTrustedStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Trusted Person Delegation',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'When handing your phone to a friend or family member, this key pauses anomaly freezes and strictly freezes Continual Learning so your AI profile is never polluted.',
          style: TextStyle(color: AegisColors.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _trustedKeyCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Trusted Person Secret Key'),
        ),
        const SizedBox(height: 18),
        const Text('Default Guest Session Timeout', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          children: [
            for (final mins in [15, 30, 60, 0])
              ChoiceChip(
                label: Text(mins == 0 ? 'Manual Lock' : '$mins min'),
                selected: _guestDurationMinutes == mins,
                onSelected: (_) => setState(() => _guestDurationMinutes = mins),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildCalibrationStep(SessionGuard guard) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Behavioral Rhythm Calibration',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Choose instant Viva Demo calibration or passive background learning powered by pre-trained CMU/HMOG baseline weights.',
          style: TextStyle(color: AegisColors.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final mode in [
              'Viva Fast Demo (2 Min)',
              'Standard (20-30 Min Background)',
              'Passive 24h Learning',
            ])
              ChoiceChip(
                label: Text(mode, style: const TextStyle(fontSize: 12)),
                selected: _calibrationMode == mode,
                onSelected: (_) => setState(() => _calibrationMode = mode),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (_calibrationMode == 'Viva Fast Demo (2 Min)') ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Calibration Progress', style: TextStyle(fontWeight: FontWeight.w700)),
                      Text(
                        '${(_calibrationProgress * 100).toStringAsFixed(0)}% • ${_capturedWindows.length} windows',
                        style: const TextStyle(color: AegisColors.cyan, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: _calibrationProgress,
                    color: AegisColors.emerald,
                    backgroundColor: AegisColors.background,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '1. Type naturally below (45+ chars) to capture dwell & flight rhythm:',
                    style: TextStyle(fontSize: 12, color: AegisColors.textSecondary),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _calibrationTypingCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      hintText: 'AegisPulse protects my device continuously without cloud tracking...',
                    ),
                    onChanged: (txt) {
                      guard.telemetryCollector.trackTextLengthDelta(txt.length);
                      if (txt.length % 12 == 0) _captureWindowFromCollector(guard);
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '2. Tap targets (6 taps) to measure tap duration & touch area:',
                    style: TextStyle(fontSize: 12, color: AegisColors.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(6, (idx) {
                      final done = _tapCount > idx;
                      return ActionChip(
                        avatar: Icon(
                          done ? Icons.check_circle : Icons.touch_app,
                          size: 16,
                          color: done ? AegisColors.emerald : AegisColors.cyan,
                        ),
                        label: Text('Target ${idx + 1}'),
                        onPressed: () {
                          setState(() => _tapCount++);
                          _captureWindowFromCollector(guard);
                        },
                      );
                    }),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '3. Swipe horizontally inside this pad (4 swipes):',
                    style: TextStyle(fontSize: 12, color: AegisColors.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onHorizontalDragEnd: (_) {
                      setState(() => _swipeCount++);
                      _captureWindowFromCollector(guard);
                    },
                    child: Container(
                      width: double.infinity,
                      height: 54,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AegisColors.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _swipeCount >= 4 ? AegisColors.emerald : AegisColors.cyan,
                        ),
                      ),
                      child: Text(
                        _swipeCount >= 4
                            ? 'Swipe Rhythm Captured ($_swipeCount/4)'
                            : 'Swipe Left / Right Here ($_swipeCount/4)',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _swipeCount >= 4 ? AegisColors.emerald : AegisColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ] else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: const [
                  Icon(Icons.auto_awesome, color: AegisColors.cyan),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Pre-trained Day-1 TFLite weights active. AegisPulse will silently refine your personalized centroid during normal daily phone usage.',
                      style: TextStyle(fontSize: 13),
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
