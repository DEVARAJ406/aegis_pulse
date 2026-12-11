import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

import '../ml/benchmark_dataset.dart';
import '../ml/feature_vector.dart';
import '../ml/telemetry_collector.dart';
import '../ml/tflite_engine.dart';
import '../platform/aegis_native_bridge.dart';
import '../storage/encrypted_database.dart';
import '../storage/secure_vault_storage.dart';

enum SessionState {
  unenrolled,
  calibrating,
  ownerActive,
  driftWarning,
  stepUpLocked,
  emergencyMode,
  trustedGuestMode,
}

extension SessionStateLabel on SessionState {
  String get wireName {
    switch (this) {
      case SessionState.unenrolled:
        return 'UNENROLLED';
      case SessionState.calibrating:
        return 'CALIBRATING';
      case SessionState.ownerActive:
        return 'OWNER_ACTIVE';
      case SessionState.driftWarning:
        return 'DRIFT_WARNING';
      case SessionState.stepUpLocked:
        return 'STEP_UP_LOCKED';
      case SessionState.emergencyMode:
        return 'EMERGENCY_MODE';
      case SessionState.trustedGuestMode:
        return 'TRUSTED_GUEST_MODE';
    }
  }

  String get displayName {
    switch (this) {
      case SessionState.unenrolled:
        return 'Unenrolled';
      case SessionState.calibrating:
        return 'Calibrating';
      case SessionState.ownerActive:
        return 'Owner Active';
      case SessionState.driftWarning:
        return 'Drift Watch';
      case SessionState.stepUpLocked:
        return 'Step-Up Locked';
      case SessionState.emergencyMode:
        return 'Emergency Sandbox';
      case SessionState.trustedGuestMode:
        return 'Trusted Guest';
    }
  }
}

enum PinCheckOutcome {
  unlockedOwner,
  enteredEmergency,
  enteredTrustedGuest,
  invalidPin,
  cooldownActive,
}

/// Central security state machine & Zero-Drift continuous authentication controller.
class SessionGuard extends ChangeNotifier {
  static const double ownerTrustThreshold = 70.0;
  static const double driftFloorThreshold = 45.0;
  static const double vaultGateThreshold = 75.0;
  static const int maxDriftBufferWindows = 2;
  static const int maxFailedAttempts = 3;
  static const int cooldownDurationSeconds = 30;

  final SecureVaultStorage secureStorage;
  final EncryptedDatabase database;
  final AegisTfliteEngine mlEngine;
  final AegisNativeBridge nativeBridge;
  final LocalAuthentication _localAuth;
  late final TelemetryCollector telemetryCollector;

  BenchmarkDataset _dataset = BenchmarkDataset.fallback();
  SessionState _state = SessionState.unenrolled;
  TrustInferenceResult _lastInference = const TrustInferenceResult(
    rawScorePercent: 91.0,
    smoothedScorePercent: 91.0,
    keystrokeMatchPercent: 92.0,
    touchMatchPercent: 90.0,
    inferenceLatencyMs: 2.1,
    usedTfliteModel: false,
  );

  int _driftWarningCount = 0;
  BehavioralFeatureVector? _lastSuspiciousVector;
  BehavioralFeatureVector? _lastRealVector;

  bool _isInitialized = false;
  bool _enableNativeBridge = true;
  bool _biometricsEnabled = false;
  bool _nativeShieldEnabled = false;
  int _guestDurationMinutes = 30;
  DateTime? _guestExpiresAt;
  Timer? _guestTimer;

  int _failedAttempts = 0;
  DateTime? _cooldownUntil;
  Timer? _cooldownTicker;

  PermissionHealth _permissionHealth = PermissionHealth.allOff();
  EmergencyMedicalProfile _medicalProfile = EmergencyMedicalProfile.defaults();
  List<InstalledAppInfo> _installedApps = [];
  Map<String, GuardedAppRule> _guardedRules = {};
  List<AuditLogEntry> _auditLogs = [];
  List<ProtectedNote> _notes = [];
  List<VaultSecretItem> _vaultSecrets = [];
  StreamSubscription<Map<dynamic, dynamic>>? _nativeTelemetrySub;

  SessionGuard({
    required this.secureStorage,
    required this.database,
    required this.mlEngine,
    required this.nativeBridge,
    LocalAuthentication? localAuth,
  }) : _localAuth = localAuth ?? LocalAuthentication() {
    telemetryCollector = TelemetryCollector(
      windowDuration: const Duration(seconds: 3),
      onWindowReady: processFeatureWindow,
    );
  }

  // Getters
  bool get isInitialized => _isInitialized;
  SessionState get state => _state;
  TrustInferenceResult get lastInference => _lastInference;
  double get trustScore => _lastInference.smoothedScorePercent;
  bool get isLocked => _state == SessionState.stepUpLocked;
  bool get isEmergencyMode => _state == SessionState.emergencyMode;
  bool get isTrustedGuestMode => _state == SessionState.trustedGuestMode;
  bool get continualLearningFrozen =>
      _state == SessionState.trustedGuestMode ||
      _state == SessionState.emergencyMode ||
      _state == SessionState.stepUpLocked;
  bool get isVaultAccessible => trustScore >= vaultGateThreshold && _state == SessionState.ownerActive;
  bool get shouldMaskSensitiveData => trustScore < ownerTrustThreshold || _state != SessionState.ownerActive;
  bool get biometricsEnabled => _biometricsEnabled;
  bool get nativeShieldEnabled => _nativeShieldEnabled;
  int get guestDurationMinutes => _guestDurationMinutes;
  Duration? get guestRemaining => _guestExpiresAt?.difference(DateTime.now());
  int get failedAttempts => _failedAttempts;
  int get cooldownRemainingSeconds {
    if (_cooldownUntil == null) return 0;
    final secs = _cooldownUntil!.difference(DateTime.now()).inSeconds;
    return secs > 0 ? secs : 0;
  }

  BenchmarkDataset get dataset => _dataset;
  PermissionHealth get permissionHealth => _permissionHealth;
  EmergencyMedicalProfile get medicalProfile => _medicalProfile;
  List<InstalledAppInfo> get installedApps => List.unmodifiable(_installedApps);
  Map<String, GuardedAppRule> get guardedRules => Map.unmodifiable(_guardedRules);
  List<AuditLogEntry> get auditLogs => List.unmodifiable(_auditLogs);
  List<ProtectedNote> get notes => List.unmodifiable(_notes);
  List<VaultSecretItem> get vaultSecrets => List.unmodifiable(_vaultSecrets);
  BehavioralFeatureVector? get lastVector => _lastRealVector;

  Future<void> initialize({
    bool tryLoadTflite = true,
    bool loadInstalledApps = true,
    bool loadDatasetAssets = true,
    bool attachNativeTelemetry = true,
    bool enableNativeBridge = true,
    bool startTelemetry = true,
  }) async {
    if (_isInitialized) return;
    _enableNativeBridge = enableNativeBridge;
    _dataset = loadDatasetAssets
        ? await BenchmarkDataset.loadFromAssets()
        : BenchmarkDataset.fallback();
    await mlEngine.initialize(tryLoadTflite: tryLoadTflite);

    final dbKey = await secureStorage.getOrCreateDatabaseKey();
    await database.open(dbKey);

    _biometricsEnabled = await secureStorage.isBiometricsEnabled();
    _guestDurationMinutes = await secureStorage.getGuestDurationMinutes();
    _failedAttempts = await secureStorage.getFailedAttempts();
    _cooldownUntil = await secureStorage.getCooldownUntil();
    _medicalProfile = await secureStorage.loadMedicalProfile();
    if (cooldownRemainingSeconds > 0) {
      _startCooldownTimer();
    }

    final savedProfile = await database.loadOwnerProfile();
    if (savedProfile != null) {
      mlEngine.loadOwnerProfile(
        centroid: savedProfile.centroid,
        stdDev: savedProfile.stdDev,
        isCustomProfile: true,
      );
    } else {
      mlEngine.loadOwnerProfile(
        centroid: _dataset.defaultCentroid,
        stdDev: _dataset.defaultStdDev,
        isCustomProfile: false,
      );
    }

    final enrolled = await secureStorage.isEnrolled();
    _state = enrolled ? SessionState.ownerActive : SessionState.unenrolled;

    await refreshWorkspaceData();
    if (loadInstalledApps) {
      await refreshAppsAndPermissions();
    }

    if (startTelemetry) {
      telemetryCollector.start();
    }
    if (attachNativeTelemetry && _enableNativeBridge) {
      _nativeTelemetrySub = nativeBridge.nativeTelemetryStream.listen(
        telemetryCollector.ingestNativeTelemetry,
        onError: (_) {},
      );
    }

    _isInitialized = true;
    await _syncNativeBridge();
    notifyListeners();
  }

  Future<void> refreshWorkspaceData() async {
    _auditLogs = await database.getAuditLogs();
    _notes = await database.getNotes();
    _vaultSecrets = await database.getVaultSecrets();
    final rules = await database.getGuardedApps();
    _guardedRules = {for (final r in rules) r.packageName: r};
    notifyListeners();
  }

  Future<void> refreshAppsAndPermissions() async {
    _permissionHealth = await nativeBridge.getPermissionHealth();
    _installedApps = await nativeBridge.getInstalledApps();
    if (_guardedRules.isEmpty && _installedApps.isNotEmpty) {
      for (final app in _installedApps) {
        final isFinanceOrSocial = app.category == 'Finance/UPI' || app.category == 'Social';
        final isEmergency = app.category == 'Emergency';
        final rule = GuardedAppRule(
          packageName: app.packageName,
          appName: app.appName,
          category: app.category,
          isGuarded: isFinanceOrSocial,
          isEmergencyWhitelisted: isEmergency,
        );
        _guardedRules[app.packageName] = rule;
        await database.upsertGuardedApp(rule);
      }
    }
    notifyListeners();
  }

  Future<void> completeOnboarding({
    required String masterPin,
    String? emergencyCode,
    String? trustedKey,
    required bool biometricsEnabled,
    required int guestDurationMinutes,
    required List<BehavioralFeatureVector> calibrationWindows,
    required String calibrationMode,
    EmergencyMedicalProfile? medicalProfile,
  }) async {
    await secureStorage.saveCredentials(
      masterPin: masterPin,
      emergencyCode: emergencyCode,
      trustedKey: trustedKey,
      biometricsEnabled: biometricsEnabled,
      guestDurationMinutes: guestDurationMinutes,
    );
    _biometricsEnabled = biometricsEnabled;
    _guestDurationMinutes = guestDurationMinutes;

    if (medicalProfile != null) {
      _medicalProfile = medicalProfile;
      await secureStorage.saveMedicalProfile(medicalProfile);
    }

    if (calibrationWindows.isNotEmpty) {
      mlEngine.enrollFromWindows(calibrationWindows);
    } else {
      mlEngine.loadOwnerProfile(
        centroid: _dataset.defaultCentroid,
        stdDev: _dataset.defaultStdDev,
        isCustomProfile: false,
      );
      mlEngine.resetEma(88.0);
    }

    await database.saveOwnerProfile(OwnerBehavioralProfile(
      centroid: mlEngine.ownerCentroid,
      stdDev: mlEngine.ownerStdDev,
      sampleCount: calibrationWindows.length,
      continualUpdates: mlEngine.continualUpdatesCount,
      calibrationMode: calibrationMode,
    ));

    _state = SessionState.ownerActive;
    _driftWarningCount = 0;
    _lastInference = TrustInferenceResult(
      rawScorePercent: 92.0,
      smoothedScorePercent: 92.0,
      keystrokeMatchPercent: 93.0,
      touchMatchPercent: 91.0,
      inferenceLatencyMs: 1.8,
      usedTfliteModel: mlEngine.isTfliteReady,
    );

    await _logEvent(
      'ENROLLMENT_COMPLETE',
      'Mode: $calibrationMode (${calibrationWindows.length} windows captured)',
      92.0,
    );
    await _syncNativeBridge();
    notifyListeners();
  }

  /// Processes a 3-second behavioral vector through the Zero-Drift state machine.
  void processFeatureWindow(
    BehavioralFeatureVector vector, {
    bool isSyntheticSimulation = false,
  }) {
    _lastRealVector = vector;

    if (_state == SessionState.unenrolled ||
        _state == SessionState.calibrating ||
        _state == SessionState.stepUpLocked) {
      return;
    }

    // In Emergency or Trusted Guest modes, anomaly lockouts & continual learning are paused.
    if (_state == SessionState.emergencyMode || _state == SessionState.trustedGuestMode) {
      final res = mlEngine.evaluate(vector, updateEma: false);
      _lastInference = res;
      notifyListeners();
      return;
    }

    final result = mlEngine.evaluate(vector);
    _lastInference = result;
    final score = result.smoothedScorePercent;

    if (score >= ownerTrustThreshold) {
      _driftWarningCount = 0;
      _state = SessionState.ownerActive;
      // Controlled Continual Learning only when verified & real telemetry
      if (!continualLearningFrozen && !isSyntheticSimulation) {
        mlEngine.adaptCentroid(vector, alpha: 0.05);
        _persistOwnerCentroidQuietly();
      }
    } else if (score >= driftFloorThreshold) {
      _driftWarningCount++;
      _lastSuspiciousVector = vector;
      if (_driftWarningCount > maxDriftBufferWindows) {
        _triggerStepUpLock(
          reason: 'Sustained drift below threshold (${score.toStringAsFixed(1)}%)',
        );
      } else {
        _state = SessionState.driftWarning;
      }
    } else {
      _lastSuspiciousVector = vector;
      _triggerStepUpLock(
        reason: 'Anomaly / potential snatch (${score.toStringAsFixed(1)}%)',
      );
    }

    notifyListeners();
  }

  void _triggerStepUpLock({required String reason}) {
    _state = SessionState.stepUpLocked;
    _logEvent('STEP_UP_LOCKED', reason, _lastInference.smoothedScorePercent);
    if (_nativeShieldEnabled) {
      nativeBridge.triggerOverlayLock(
        reason: reason,
        trustScore: _lastInference.smoothedScorePercent,
      );
    }
    _syncNativeBridge();
  }

  void lockManually() {
    _triggerStepUpLock(reason: 'Manual security lock engaged');
    notifyListeners();
  }

  /// Validates PIN / Emergency Code / Trusted Key on the Step-Up Lock screen.
  Future<PinCheckOutcome> submitLockScreenCode(String code, {int? overrideGuestMinutes}) async {
    if (cooldownRemainingSeconds > 0) {
      return PinCheckOutcome.cooldownActive;
    }

    if (await secureStorage.verifyMasterPin(code)) {
      await _unlockAsVerifiedOwner(method: 'Master PIN');
      return PinCheckOutcome.unlockedOwner;
    }

    if (await secureStorage.verifyEmergencyCode(code)) {
      await enterEmergencyMode();
      return PinCheckOutcome.enteredEmergency;
    }

    if (await secureStorage.verifyTrustedKey(code)) {
      await enterTrustedGuestMode(durationMinutes: overrideGuestMinutes ?? _guestDurationMinutes);
      return PinCheckOutcome.enteredTrustedGuest;
    }

    // Wrong code -> progressive cooldown
    _failedAttempts++;
    await secureStorage.setFailedAttempts(_failedAttempts);
    if (_failedAttempts >= maxFailedAttempts) {
      _cooldownUntil = DateTime.now().add(const Duration(seconds: cooldownDurationSeconds));
      await secureStorage.setCooldownUntil(_cooldownUntil);
      _startCooldownTimer();
      await _logEvent(
        'PIN_COOLDOWN_TRIGGERED',
        '3 failed attempts -> ${cooldownDurationSeconds}s cooldown',
        _lastInference.smoothedScorePercent,
      );
      notifyListeners();
      return PinCheckOutcome.cooldownActive;
    } else {
      await _logEvent(
        'PIN_FAILED_ATTEMPT',
        'Attempt $_failedAttempts of $maxFailedAttempts',
        _lastInference.smoothedScorePercent,
      );
    }
    notifyListeners();
    return PinCheckOutcome.invalidPin;
  }

  Future<bool> authenticateWithBiometrics() async {
    if (!_biometricsEnabled || cooldownRemainingSeconds > 0) return false;
    try {
      final didAuth = await _localAuth.authenticate(
        localizedReason: 'Verify owner identity to unlock AegisPulse and adapt behavioral drift',
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
      if (didAuth) {
        await _unlockAsVerifiedOwner(method: 'Device Biometric');
      }
      return didAuth;
    } catch (_) {
      return false;
    }
  }

  Future<void> _unlockAsVerifiedOwner({required String method}) async {
    _failedAttempts = 0;
    _cooldownUntil = null;
    _cooldownTicker?.cancel();
    await secureStorage.setFailedAttempts(0);
    await secureStorage.setCooldownUntil(null);

    // Post-Verification Drift Adaptation absorbs legitimate fatigue/injury drift
    if (_lastSuspiciousVector != null) {
      mlEngine.adaptCentroid(_lastSuspiciousVector!, alpha: 0.15);
      _lastSuspiciousVector = null;
      await _persistOwnerCentroidQuietly();
    }

    _guestTimer?.cancel();
    _guestExpiresAt = null;
    _driftWarningCount = 0;
    _state = SessionState.ownerActive;
    mlEngine.resetEma(88.0);
    _lastInference = TrustInferenceResult(
      rawScorePercent: 88.0,
      smoothedScorePercent: 88.0,
      keystrokeMatchPercent: _lastInference.keystrokeMatchPercent,
      touchMatchPercent: _lastInference.touchMatchPercent,
      inferenceLatencyMs: _lastInference.inferenceLatencyMs,
      usedTfliteModel: mlEngine.isTfliteReady,
    );

    await nativeBridge.dismissOverlayLock();
    await _logEvent('OWNER_VERIFIED', 'Unlocked via $method (Drift Adapted)', 88.0);
    await _syncNativeBridge();
    notifyListeners();
  }

  Future<void> enterEmergencyMode() async {
    _guestTimer?.cancel();
    _guestExpiresAt = null;
    _failedAttempts = 0;
    _cooldownUntil = null;
    _state = SessionState.emergencyMode;
    await nativeBridge.dismissOverlayLock();
    await _logEvent('EMERGENCY_MODE_ACTIVE', 'Restricted sandbox activated', trustScore);
    await _syncNativeBridge();
    notifyListeners();
  }

  Future<void> enterTrustedGuestMode({int durationMinutes = 30}) async {
    _failedAttempts = 0;
    _cooldownUntil = null;
    _state = SessionState.trustedGuestMode;
    _guestTimer?.cancel();
    if (durationMinutes > 0) {
      _guestExpiresAt = DateTime.now().add(Duration(minutes: durationMinutes));
      _guestTimer = Timer(Duration(minutes: durationMinutes), () {
        endTrustedGuestSession();
      });
    } else {
      _guestExpiresAt = null;
    }
    await nativeBridge.dismissOverlayLock();
    await _logEvent(
      'TRUSTED_GUEST_ACTIVE',
      'Continual learning frozen (${durationMinutes > 0 ? "${durationMinutes}m" : "Manual"})',
      trustScore,
    );
    await _syncNativeBridge();
    notifyListeners();
  }

  Future<void> endTrustedGuestSession() async {
    _guestTimer?.cancel();
    _guestExpiresAt = null;
    await _logEvent('TRUSTED_GUEST_ENDED', 'Guest session ended; owner lock engaged', trustScore);
    _triggerStepUpLock(reason: 'Guest session ended');
    notifyListeners();
  }

  Future<void> toggleNativeShield(bool enabled) async {
    _nativeShieldEnabled = enabled;
    if (enabled) {
      await nativeBridge.startMonitoringService();
    } else {
      await nativeBridge.stopMonitoringService();
    }
    await _syncNativeBridge();
    await _logEvent(
      enabled ? 'SHIELD_STARTED' : 'SHIELD_PAUSED',
      'OS Background App Guard ${enabled ? "enabled" : "paused"}',
      trustScore,
    );
    notifyListeners();
  }

  Future<void> toggleAppGuard(InstalledAppInfo app, bool isGuarded) async {
    final existing = _guardedRules[app.packageName];
    final updated = (existing ??
            GuardedAppRule(
              packageName: app.packageName,
              appName: app.appName,
              category: app.category,
              isGuarded: isGuarded,
              isEmergencyWhitelisted: app.category == 'Emergency',
            ))
        .copyWith(isGuarded: isGuarded);
    _guardedRules[app.packageName] = updated;
    await database.upsertGuardedApp(updated);
    await _syncNativeBridge();
    notifyListeners();
  }

  Future<void> toggleEmergencyWhitelist(InstalledAppInfo app, bool whitelisted) async {
    final existing = _guardedRules[app.packageName];
    final updated = (existing ??
            GuardedAppRule(
              packageName: app.packageName,
              appName: app.appName,
              category: app.category,
              isGuarded: false,
              isEmergencyWhitelisted: whitelisted,
            ))
        .copyWith(isEmergencyWhitelisted: whitelisted);
    _guardedRules[app.packageName] = updated;
    await database.upsertGuardedApp(updated);
    await _syncNativeBridge();
    notifyListeners();
  }

  // Viva Evaluation Lab Helpers
  void injectIntruderProfile(IntruderProfile profile) {
    if (profile.samples.isEmpty) return;
    // Inject up to 3 consecutive attacker windows to demonstrate EMA drop & step-up freeze
    final rounds = profile.samples.length >= 3 ? profile.samples.length : 3;
    for (var i = 0; i < rounds; i++) {
      final sample = profile.samples[i % profile.samples.length];
      processFeatureWindow(sample, isSyntheticSimulation: true);
      if (_state == SessionState.stepUpLocked) break;
    }
  }

  void simulateFatigueDriftStep(int stepIndex) {
    if (_dataset.fatigueDriftSequence.isEmpty) return;
    final idx = stepIndex.clamp(0, _dataset.fatigueDriftSequence.length - 1);
    final vec = _dataset.fatigueDriftSequence[idx];
    // Simulate fatigue drift with gentle adaptation in owner mode
    final res = mlEngine.evaluate(vec);
    _lastInference = res;
    _lastRealVector = vec;
    if (res.smoothedScorePercent >= driftFloorThreshold && _state == SessionState.ownerActive) {
      if (res.smoothedScorePercent < ownerTrustThreshold) {
        _state = SessionState.driftWarning;
      }
      mlEngine.adaptCentroid(vec, alpha: 0.08);
    }
    notifyListeners();
  }

  List<ThresholdEvaluationPoint> computeLiveRocCurve() {
    return mlEngine.evaluateRocCurve(_dataset);
  }

  // Notes & Vault CRUD
  Future<void> saveNote(ProtectedNote note) async {
    await database.upsertNote(note);
    _notes = await database.getNotes();
    notifyListeners();
  }

  Future<void> deleteNote(int id) async {
    await database.deleteNote(id);
    _notes = await database.getNotes();
    notifyListeners();
  }

  Future<void> addVaultSecret(VaultSecretItem item) async {
    await database.addVaultSecret(item);
    _vaultSecrets = await database.getVaultSecrets();
    notifyListeners();
  }

  Future<void> updateMedicalProfile(EmergencyMedicalProfile profile) async {
    _medicalProfile = profile;
    await secureStorage.saveMedicalProfile(profile);
    notifyListeners();
  }

  void _startCooldownTimer() {
    _cooldownTicker?.cancel();
    _cooldownTicker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (cooldownRemainingSeconds <= 0) {
        _cooldownUntil = null;
        _failedAttempts = 0;
        secureStorage.setFailedAttempts(0);
        secureStorage.setCooldownUntil(null);
        timer.cancel();
      }
      notifyListeners();
    });
  }

  Future<void> _persistOwnerCentroidQuietly() async {
    await database.saveOwnerProfile(OwnerBehavioralProfile(
      centroid: mlEngine.ownerCentroid,
      stdDev: mlEngine.ownerStdDev,
      sampleCount: 30,
      continualUpdates: mlEngine.continualUpdatesCount,
      calibrationMode: 'adaptive',
    ));
  }

  Future<void> _logEvent(String type, String detail, double score) async {
    final entry = AuditLogEntry(
      eventType: type,
      detail: detail,
      trustScore: score,
      createdAt: DateTime.now(),
    );
    await database.insertAuditLog(entry);
    _auditLogs = await database.getAuditLogs();
  }

  Future<void> _syncNativeBridge() async {
    if (!_enableNativeBridge) return;
    final guarded = _guardedRules.values
        .where((r) => r.isGuarded)
        .map((r) => r.packageName)
        .toList();
    final emergency = _guardedRules.values
        .where((r) => r.isEmergencyWhitelisted)
        .map((r) => r.packageName)
        .toList();

    await nativeBridge.syncProtectionState(
      securityState: _state.wireName,
      trustScore: trustScore,
      guardedPackages: guarded,
      emergencyPackages: emergency,
      masterHash: await secureStorage.getRawStoredMasterHash(),
      emergencyHash: await secureStorage.getRawStoredEmergencyHash(),
      trustedHash: await secureStorage.getRawStoredTrustedHash(),
    );
  }

  @override
  void dispose() {
    telemetryCollector.stop();
    _nativeTelemetrySub?.cancel();
    _cooldownTicker?.cancel();
    _guestTimer?.cancel();
    mlEngine.dispose();
    super.dispose();
  }
}
