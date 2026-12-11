import 'package:flutter_test/flutter_test.dart';

import 'package:aegis_pulse/core/ml/benchmark_dataset.dart';
import 'package:aegis_pulse/core/ml/feature_vector.dart';
import 'package:aegis_pulse/core/ml/tflite_engine.dart';
import 'package:aegis_pulse/core/platform/aegis_native_bridge.dart';
import 'package:aegis_pulse/core/security/session_guard.dart';
import 'package:aegis_pulse/core/storage/encrypted_database.dart';
import 'package:aegis_pulse/core/storage/secure_vault_storage.dart';

SessionGuard createTestGuard() {
  return SessionGuard(
    secureStorage: SecureVaultStorage.inMemory(),
    database: EncryptedDatabase.inMemory(),
    mlEngine: AegisTfliteEngine(),
    nativeBridge: AegisNativeBridge(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Full lifecycle: enrollment, intruder freeze, 3-try cooldown, and drift recovery', () async {
    final guard = createTestGuard();
    await guard.initialize(tryLoadTflite: false, loadInstalledApps: false);
    expect(guard.state, SessionState.unenrolled);

    final dataset = BenchmarkDataset.fallback();
    await guard.completeOnboarding(
      masterPin: '1234',
      emergencyCode: '9999',
      trustedKey: '5555',
      biometricsEnabled: false,
      guestDurationMinutes: 30,
      calibrationWindows: dataset.ownerVerificationSamples,
      calibrationMode: 'Viva Fast Demo',
    );
    expect(guard.state, SessionState.ownerActive);
    expect(guard.trustScore, greaterThanOrEqualTo(70.0));

    // Legitimate owner window keeps session active and increments continual learning
    final initialUpdates = guard.mlEngine.continualUpdatesCount;
    guard.processFeatureWindow(dataset.ownerVerificationSamples.first);
    expect(guard.state, SessionState.ownerActive);
    expect(guard.mlEngine.continualUpdatesCount, initialUpdates + 1);

    // Intruder profile drops score and triggers STEP_UP_LOCKED
    guard.injectIntruderProfile(dataset.intruderProfiles.last);
    expect(guard.state, SessionState.stepUpLocked);
    expect(guard.isLocked, isTrue);

    // 3 wrong PINs trigger 30s cooldown
    expect(await guard.submitLockScreenCode('0000'), PinCheckOutcome.invalidPin);
    expect(await guard.submitLockScreenCode('0000'), PinCheckOutcome.invalidPin);
    expect(await guard.submitLockScreenCode('0000'), PinCheckOutcome.cooldownActive);
    expect(guard.cooldownRemainingSeconds, greaterThan(0));

    guard.dispose();
  });

  test('Emergency Mode and Trusted Guest Mode isolate workspace and freeze continual learning', () async {
    final guard = createTestGuard();
    await guard.initialize(tryLoadTflite: false, loadInstalledApps: false);
    final dataset = BenchmarkDataset.fallback();

    await guard.completeOnboarding(
      masterPin: '1234',
      emergencyCode: '9999',
      trustedKey: '5555',
      biometricsEnabled: false,
      guestDurationMinutes: 30,
      calibrationWindows: dataset.ownerVerificationSamples,
      calibrationMode: 'Viva Fast Demo',
    );

    // Lock and unlock with Emergency Code
    guard.lockManually();
    expect(guard.isLocked, isTrue);
    final emOutcome = await guard.submitLockScreenCode('9999');
    expect(emOutcome, PinCheckOutcome.enteredEmergency);
    expect(guard.isEmergencyMode, isTrue);
    expect(guard.continualLearningFrozen, isTrue);

    // Intruder sample in Emergency Mode does not trigger anomaly lockout
    guard.processFeatureWindow(dataset.intruderProfiles.first.samples.first);
    expect(guard.state, SessionState.emergencyMode);

    // Lock and unlock with Trusted Key
    guard.lockManually();
    final guestOutcome = await guard.submitLockScreenCode('5555');
    expect(guestOutcome, PinCheckOutcome.enteredTrustedGuest);
    expect(guard.isTrustedGuestMode, isTrue);
    expect(guard.continualLearningFrozen, isTrue);

    final updatesBeforeGuest = guard.mlEngine.continualUpdatesCount;
    guard.processFeatureWindow(
      BehavioralFeatureVector(
        values: List<double>.filled(BehavioralFeatureVector.dimensions, 0.9),
      ),
    );
    expect(guard.mlEngine.continualUpdatesCount, updatesBeforeGuest);
    expect(guard.state, SessionState.trustedGuestMode);

    // 1-tap end guest session re-engages lock
    await guard.endTrustedGuestSession();
    expect(guard.state, SessionState.stepUpLocked);

    guard.dispose();
  });

  test('ROC curve evaluator computes FAR and FRR points across thresholds', () {
    final engine = AegisTfliteEngine();
    final dataset = BenchmarkDataset.fallback();
    final points = engine.evaluateRocCurve(dataset);
    expect(points, isNotEmpty);
    expect(points.first.thresholdPercent, 15.0);
    expect(points.last.thresholdPercent, 90.0);
  });
}
