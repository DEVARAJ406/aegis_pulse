import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aegis_pulse/core/ml/benchmark_dataset.dart';
import 'package:aegis_pulse/core/ml/tflite_engine.dart';
import 'package:aegis_pulse/core/platform/aegis_native_bridge.dart';
import 'package:aegis_pulse/core/security/session_guard.dart';
import 'package:aegis_pulse/core/storage/encrypted_database.dart';
import 'package:aegis_pulse/core/storage/secure_vault_storage.dart';
import 'package:aegis_pulse/main.dart';

void main() {
  testWidgets('AegisPulse shows enrollment wizard when unenrolled', (WidgetTester tester) async {
    final guard = SessionGuard(
      secureStorage: SecureVaultStorage.inMemory(),
      database: EncryptedDatabase.inMemory(),
      mlEngine: AegisTfliteEngine(),
      nativeBridge: AegisNativeBridge(),
    );
    await guard.initialize(
      tryLoadTflite: false,
      loadInstalledApps: false,
      loadDatasetAssets: false,
      attachNativeTelemetry: false,
    );

    await tester.pumpWidget(AegisPulseApp(sessionGuard: guard, autoInitialize: false));
    await tester.pumpAndSettle();

    expect(find.text('AegisPulse Enrollment'), findsOneWidget);
    expect(find.text('Master Identity & Biometrics'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    guard.dispose();
  });

  testWidgets('AegisPulse shows Shield dashboard & Live AI HUD once enrolled', (WidgetTester tester) async {
    final guard = SessionGuard(
      secureStorage: SecureVaultStorage.inMemory(),
      database: EncryptedDatabase.inMemory(),
      mlEngine: AegisTfliteEngine(),
      nativeBridge: AegisNativeBridge(),
    );
    await guard.initialize(
      tryLoadTflite: false,
      loadInstalledApps: false,
      loadDatasetAssets: false,
      attachNativeTelemetry: false,
    );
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

    await tester.pumpWidget(AegisPulseApp(sessionGuard: guard, autoInitialize: false));
    await tester.pumpAndSettle();

    expect(find.text('AegisPulse'), findsOneWidget);
    expect(find.text('OS Background App Guard'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    guard.dispose();
  });
}
