# AegisPulse — Zero-Drift Continuous Identity Shield

**Package ID:** `com.aegispulse.zeroauth`  
**Tagline:** *Zero-Drift Privacy-Preserving Continuous Authentication*

AegisPulse combines a **Play Store–grade Native Android App Locker** (`AegisForegroundService`, `AppMonitorManager` via `UsageStatsManager`, privacy-strict `AegisAccessibilityService`, and `SystemOverlayLockManager` via `SYSTEM_ALERT_WINDOW`) with a **Self-Contained Protected Workspace & Viva Evaluation Lab** powered by an on-device **TensorFlow Lite + Zero-Drift Continual Learning** engine.

## Architecture Overview
- `lib/core/ml/` — 12-D behavioral feature extraction (`TelemetryCollector`), `BenchmarkDataset` loader (`assets/datasets/benchmark_profiles.json`), and `AegisTfliteEngine` (TFLite neural trust scorer + Mahalanobis/Cosine fallback + EMA smoothing + Continual Learning).
- `lib/core/security/session_guard.dart` — Global Zero-Drift state machine (`UNENROLLED`, `CALIBRATING`, `OWNER_ACTIVE`, `DRIFT_WARNING`, `STEP_UP_LOCKED`, `EMERGENCY_MODE`, `TRUSTED_GUEST_MODE`) with 3-attempt 30s PIN cooldown and post-verification drift adaptation.
- `lib/core/storage/` — `flutter_secure_storage` + AES-256 `sqflite_sqlcipher` encrypted local database.
- `android/app/src/main/kotlin/com/aegispulse/zeroauth/` — Native Kotlin services bridged via `MethodChannel` & `EventChannel`.
- `lib/features/` — Onboarding & Dual-Mode Calibration Wizard, Shield Command Center (with Prominent Disclosures), App Guard Manager, Protected Workspace (Wallet/UPI, Private Notes, Confidential Feed, >=75% Trust Vault), Emergency Sandbox, Step-Up Lock Overlay, and Viva Evaluation Lab (FAR/FRR/EER chart & attack/fatigue simulators).
