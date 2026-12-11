# AegisPulse Release APK & Play Store AAB Guide

## 1. Automated CI/CD Build (GitHub Actions / Codemagic)
Push this repository to GitHub (`main` or `master` branch) and open the **Actions** tab:
- Trains & compiles `assets/models/aegispulse_trust_model.tflite` via `scripts/generate_tflite_model.py`
- Generates the Android Gradle runner and applies `scripts/configure_android.py`
- Runs `flutter analyze` and `flutter test`
- Produces and uploads both:
  - `aegispulse-release-apk` (`app-release.apk`)
  - `aegispulse-release-aab` (`app-release.aab`)

## 2. Local Release Signing Setup
When building locally with Flutter + Android SDK installed:

```bash
# 1. Generate the release upload keystore (run once; back up securely)
keytool -genkey -v -keystore android/app/aegispulse-upload-key.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias aegispulse_key

# 2. Generate TFLite model (optional; engine also includes calibrated fallback)
pip install numpy tensorflow-cpu
python scripts/generate_tflite_model.py

# 3. Generate Android runner & configure AegisPulse native files
flutter create --platforms=android --org com.aegispulse --project-name aegis_pulse .
python scripts/configure_android.py

# 4. Build Release APK & App Bundle
flutter pub get
flutter build apk --release --split-per-abi
flutter build appbundle --release
```

## 3. Google Play Console Declarations
- **Data Safety:** Declare *"No data collected or shared with third parties"* and *"Data is encrypted locally on device."*
- **AccessibilityService Declaration:** Explain that `AegisAccessibilityService` only measures anonymous timing deltas (`canRetrieveWindowContent="false"`) for continuous anti-snatch security, and provide a short screencast of the in-app Prominent Disclosure modal.
