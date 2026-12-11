import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';

class PermissionHealth {
  final bool usageAccess;
  final bool overlayAccess;
  final bool accessibilityService;
  final bool batteryOptimizationExempt;
  final bool notificationsAllowed;

  const PermissionHealth({
    required this.usageAccess,
    required this.overlayAccess,
    required this.accessibilityService,
    required this.batteryOptimizationExempt,
    required this.notificationsAllowed,
  });

  factory PermissionHealth.allOff() => const PermissionHealth(
        usageAccess: false,
        overlayAccess: false,
        accessibilityService: false,
        batteryOptimizationExempt: false,
        notificationsAllowed: false,
      );

  int get grantedCount => [
        usageAccess,
        overlayAccess,
        accessibilityService,
        batteryOptimizationExempt,
        notificationsAllowed,
      ].where((v) => v).length;

  bool get isFullyOperational => usageAccess && overlayAccess && accessibilityService;
}

class InstalledAppInfo {
  final String packageName;
  final String appName;
  final String category;
  final Uint8List? iconBytes;

  const InstalledAppInfo({
    required this.packageName,
    required this.appName,
    required this.category,
    this.iconBytes,
  });
}

/// MethodChannel + EventChannel bridge to the native Kotlin AegisPulse OS engine.
///
/// Degrades gracefully in unit tests or desktop hosts where Android channels are absent.
class AegisNativeBridge {
  static const MethodChannel _methodChannel = MethodChannel('com.aegispulse.zeroauth/security');
  static const EventChannel _telemetryChannel = EventChannel('com.aegispulse.zeroauth/telemetry');

  Stream<Map<dynamic, dynamic>>? _telemetryStream;

  Stream<Map<dynamic, dynamic>> get nativeTelemetryStream {
    _telemetryStream ??= _telemetryChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .cast<Map<dynamic, dynamic>>()
        .handleError((_) {});
    return _telemetryStream!;
  }

  Future<PermissionHealth> getPermissionHealth() async {
    try {
      final res = await _methodChannel.invokeMapMethod<String, dynamic>('getPermissionHealth');
      if (res == null) return PermissionHealth.allOff();
      return PermissionHealth(
        usageAccess: res['usageAccess'] as bool? ?? false,
        overlayAccess: res['overlayAccess'] as bool? ?? false,
        accessibilityService: res['accessibilityService'] as bool? ?? false,
        batteryOptimizationExempt: res['batteryOptimizationExempt'] as bool? ?? false,
        notificationsAllowed: res['notificationsAllowed'] as bool? ?? true,
      );
    } catch (_) {
      return PermissionHealth.allOff();
    }
  }

  Future<void> requestUsageAccessSettings() async =>
      _safeInvoke('requestUsageAccessSettings');

  Future<void> requestOverlayPermission() async =>
      _safeInvoke('requestOverlayPermission');

  Future<void> requestAccessibilitySettings() async =>
      _safeInvoke('requestAccessibilitySettings');

  Future<void> requestBatteryOptimizationExemption() async =>
      _safeInvoke('requestBatteryOptimizationExemption');

  Future<void> requestNotificationPermission() async =>
      _safeInvoke('requestNotificationPermission');

  Future<void> startMonitoringService() async =>
      _safeInvoke('startMonitoringService');

  Future<void> stopMonitoringService() async =>
      _safeInvoke('stopMonitoringService');

  Future<void> syncProtectionState({
    required String securityState,
    required double trustScore,
    required List<String> guardedPackages,
    required List<String> emergencyPackages,
    String? masterHash,
    String? emergencyHash,
    String? trustedHash,
  }) async {
    await _safeInvoke('updateProtectionState', {
      'securityState': securityState,
      'trustScore': trustScore,
      'guardedPackages': guardedPackages,
      'emergencyPackages': emergencyPackages,
      'masterHash': masterHash,
      'emergencyHash': emergencyHash,
      'trustedHash': trustedHash,
    });
  }

  Future<void> triggerOverlayLock({required String reason, required double trustScore}) async {
    await _safeInvoke('triggerOverlayLock', {
      'reason': reason,
      'trustScore': trustScore,
    });
  }

  Future<void> dismissOverlayLock() async => _safeInvoke('dismissOverlayLock');

  Future<bool> launchApp(String packageName) async {
    try {
      final res = await _methodChannel.invokeMethod<bool>('launchApp', {'packageName': packageName});
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<List<InstalledAppInfo>> getInstalledApps() async {
    try {
      final rawList = await _methodChannel.invokeListMethod<dynamic>('getInstalledApps');
      if (rawList != null && rawList.isNotEmpty) {
        return rawList.map((item) {
          final map = Map<String, dynamic>.from(item as Map);
          final iconB64 = map['iconBase64'] as String?;
          return InstalledAppInfo(
            packageName: map['packageName'] as String,
            appName: map['appName'] as String,
            category: map['category'] as String? ?? 'Other',
            iconBytes: (iconB64 != null && iconB64.isNotEmpty) ? base64Decode(iconB64) : null,
          );
        }).toList();
      }
    } catch (_) {
      // Fallback sample apps when not running on an Android device
    }
    return _fallbackSampleApps();
  }

  Future<void> _safeInvoke(String method, [Map<String, dynamic>? args]) async {
    try {
      await _methodChannel.invokeMethod<dynamic>(method, args);
    } catch (_) {
      // Non-Android / unit test environment
    }
  }

  List<InstalledAppInfo> _fallbackSampleApps() => const [
        InstalledAppInfo(
          packageName: 'com.google.android.apps.nbu.paisa.user',
          appName: 'Google Pay (GPay)',
          category: 'Finance/UPI',
        ),
        InstalledAppInfo(
          packageName: 'com.phonepe.app',
          appName: 'PhonePe',
          category: 'Finance/UPI',
        ),
        InstalledAppInfo(
          packageName: 'com.whatsapp',
          appName: 'WhatsApp',
          category: 'Social',
        ),
        InstalledAppInfo(
          packageName: 'com.instagram.android',
          appName: 'Instagram',
          category: 'Social',
        ),
        InstalledAppInfo(
          packageName: 'com.google.android.apps.photos',
          appName: 'Google Photos',
          category: 'Media',
        ),
        InstalledAppInfo(
          packageName: 'com.google.android.gm',
          appName: 'Gmail',
          category: 'Work',
        ),
        InstalledAppInfo(
          packageName: 'com.google.android.dialer',
          appName: 'Phone Dialer',
          category: 'Emergency',
        ),
        InstalledAppInfo(
          packageName: 'com.google.android.apps.maps',
          appName: 'Google Maps',
          category: 'Emergency',
        ),
      ];
}
