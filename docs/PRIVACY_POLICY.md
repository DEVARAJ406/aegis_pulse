# Privacy Policy for AegisPulse

**Effective Date:** December 11, 2026  
**Package ID:** `com.aegispulse.zeroauth`

## 1. Zero-Cloud & On-Device Guarantee
AegisPulse operates **100% locally on your Android device**. The release build does not request `android.permission.INTERNET` in the main application manifest and transmits **zero** personal, behavioral, or usage data to any external server or third party.

## 2. What Telemetry Is Processed Locally
To detect unauthorized post-unlock device snatching, AegisPulse processes strictly anonymous, numerical interaction timing metrics:
- Keystroke dwell time (ms), flight time (ms), typing cadence, and backspace ratio
- Touch tap duration, contact pressure/area, swipe velocity, swipe angle variance, and scroll interval

**AegisPulse NEVER reads, logs, stores, or transmits:**
- Typed characters, passwords, PINs, messages, or text content
- Password fields (`isPassword = true` events are explicitly ignored)
- Screen screenshots or window content (`android:canRetrieveWindowContent="false"`)

## 3. AccessibilityService API Disclosure
When enabled by the user to protect third-party apps (such as Banking/UPI or Messaging apps), AegisPulse uses Android's `AccessibilityService` exclusively to measure anonymous timing intervals between touch and typing events.

## 4. Local Encryption
All enrolled behavioral centroids, audit logs, protected notes, and vault items are encrypted locally using **AES-256 SQLCipher** with keys protected by Android Keystore (`EncryptedSharedPreferences`). Master PIN, Emergency Code, and Trusted Person Key are stored solely as salted SHA-256 hashes.
