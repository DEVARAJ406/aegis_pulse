import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/ml/telemetry_collector.dart';
import 'core/ml/tflite_engine.dart';
import 'core/platform/aegis_native_bridge.dart';
import 'core/security/session_guard.dart';
import 'core/storage/encrypted_database.dart';
import 'core/storage/secure_vault_storage.dart';
import 'core/theme/aegis_theme.dart';
import 'features/app_guard/app_guard_screen.dart';
import 'features/common/live_ai_hud.dart';
import 'features/emergency/emergency_sandbox_screen.dart';
import 'features/lock/step_up_lock_overlay.dart';
import 'features/onboarding/onboarding_wizard_screen.dart';
import 'features/shield/shield_dashboard_screen.dart';
import 'features/viva_lab/viva_lab_screen.dart';
import 'features/workspace/protected_workspace_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final guard = SessionGuard(
    secureStorage: SecureVaultStorage.production(),
    database: EncryptedDatabase.production(),
    mlEngine: AegisTfliteEngine(),
    nativeBridge: AegisNativeBridge(),
  );
  runApp(AegisPulseApp(sessionGuard: guard));
}

class AegisPulseApp extends StatefulWidget {
  final SessionGuard sessionGuard;
  final bool autoInitialize;

  const AegisPulseApp({
    super.key,
    required this.sessionGuard,
    this.autoInitialize = true,
  });

  @override
  State<AegisPulseApp> createState() => _AegisPulseAppState();
}

class _AegisPulseAppState extends State<AegisPulseApp> {
  @override
  void initState() {
    super.initState();
    if (widget.autoInitialize) {
      widget.sessionGuard.initialize();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<SessionGuard>.value(
      value: widget.sessionGuard,
      child: MaterialApp(
        title: 'AegisPulse',
        debugShowCheckedModeBanner: false,
        theme: AegisTheme.darkTheme(),
        home: const _AegisRootRouter(),
      ),
    );
  }
}

class _AegisRootRouter extends StatelessWidget {
  const _AegisRootRouter();

  @override
  Widget build(BuildContext context) {
    final guard = context.watch<SessionGuard>();

    if (!guard.isInitialized) {
      return const _SplashIntegrityScreen();
    }

    Widget activeScreen;
    if (guard.state == SessionState.unenrolled) {
      activeScreen = const OnboardingWizardScreen();
    } else if (guard.isEmergencyMode) {
      activeScreen = const EmergencySandboxScreen();
    } else {
      activeScreen = const _HomeShell();
    }

    return AegisTelemetryScope(
      collector: guard.telemetryCollector,
      child: Stack(
        children: [
          activeScreen,
          if (guard.isLocked) const StepUpLockOverlay(),
        ],
      ),
    );
  }
}

class _SplashIntegrityScreen extends StatelessWidget {
  const _SplashIntegrityScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_moon_outlined, size: 64, color: AegisColors.cyan),
            SizedBox(height: 16),
            Text(
              'AegisPulse',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 6),
            Text(
              'Zero-Drift Continuous Identity Shield',
              style: TextStyle(color: AegisColors.textSecondary, fontSize: 13),
            ),
            SizedBox(height: 24),
            CircularProgressIndicator(color: AegisColors.cyan),
            SizedBox(height: 12),
            Text(
              'Verifying SQLCipher & TFLite integrity...',
              style: TextStyle(fontSize: 12, color: AegisColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeShell extends StatefulWidget {
  const _HomeShell();

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  int _selectedIndex = 0;

  static const _screens = [
    ShieldDashboardScreen(),
    AppGuardScreen(),
    ProtectedWorkspaceScreen(),
    VivaLabScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.shield_outlined, color: AegisColors.cyan),
            SizedBox(width: 8),
            Text('AegisPulse', style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Lock Session',
            icon: const Icon(Icons.lock_outline),
            onPressed: () => context.read<SessionGuard>().lockManually(),
          ),
        ],
      ),
      body: Column(
        children: [
          const LiveAiHud(),
          Expanded(child: _screens[_selectedIndex]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.shield_outlined),
            selectedIcon: Icon(Icons.shield, color: AegisColors.cyan),
            label: 'Shield',
          ),
          NavigationDestination(
            icon: Icon(Icons.apps_outlined),
            selectedIcon: Icon(Icons.apps, color: AegisColors.cyan),
            label: 'App Guard',
          ),
          NavigationDestination(
            icon: Icon(Icons.workspaces_outlined),
            selectedIcon: Icon(Icons.workspaces, color: AegisColors.cyan),
            label: 'Workspace',
          ),
          NavigationDestination(
            icon: Icon(Icons.analytics_outlined),
            selectedIcon: Icon(Icons.analytics, color: AegisColors.cyan),
            label: 'Viva Lab',
          ),
        ],
      ),
    );
  }
}
