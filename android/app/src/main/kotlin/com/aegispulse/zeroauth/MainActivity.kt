package com.aegispulse.zeroauth

import android.Manifest
import android.accessibilityservice.AccessibilityServiceInfo
import android.app.AppOpsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import android.util.Base64
import android.view.accessibility.AccessibilityManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.aegispulse.zeroauth/security"
        private const val EVENT_CHANNEL = "com.aegispulse.zeroauth/telemetry"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    AegisTelemetryBus.attach(events)
                }

                override fun onCancel(arguments: Any?) {
                    AegisTelemetryBus.detach()
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPermissionHealth" -> result.success(getPermissionHealth())
                    "requestUsageAccessSettings" -> {
                        startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    }
                    "requestOverlayPermission" -> {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName")
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    }
                    "requestAccessibilitySettings" -> {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    }
                    "requestBatteryOptimizationExemption" -> {
                        val intent = Intent(
                            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                            Uri.parse("package:$packageName")
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    }
                    "requestNotificationPermission" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                901
                            )
                        }
                        result.success(true)
                    }
                    "startMonitoringService" -> {
                        val svc = Intent(this, AegisForegroundService::class.java)
                        ContextCompat.startForegroundService(this, svc)
                        result.success(true)
                    }
                    "stopMonitoringService" -> {
                        stopService(Intent(this, AegisForegroundService::class.java))
                        result.success(true)
                    }
                    "updateProtectionState" -> {
                        val state = call.argument<String>("securityState") ?: "OWNER_ACTIVE"
                        val trust = call.argument<Double>("trustScore") ?: 90.0
                        val guarded = call.argument<List<String>>("guardedPackages") ?: emptyList()
                        val emergency = call.argument<List<String>>("emergencyPackages") ?: emptyList()
                        val masterHash = call.argument<String>("masterHash")
                        val emergencyHash = call.argument<String>("emergencyHash")
                        val trustedHash = call.argument<String>("trustedHash")
                        AegisPreferencesBridge.updateProtectionState(
                            this,
                            state,
                            trust,
                            guarded,
                            emergency,
                            masterHash,
                            emergencyHash,
                            trustedHash
                        )
                        result.success(true)
                    }
                    "triggerOverlayLock" -> {
                        val reason = call.argument<String>("reason") ?: "Behavioral anomaly detected"
                        SystemOverlayLockManager.show(this, reason)
                        result.success(true)
                    }
                    "dismissOverlayLock" -> {
                        SystemOverlayLockManager.dismiss(this)
                        result.success(true)
                    }
                    "getInstalledApps" -> {
                        result.success(queryInstalledApps())
                    }
                    "launchApp" -> {
                        val targetPkg = call.argument<String>("packageName")
                        if (targetPkg != null) {
                            val launch = packageManager.getLaunchIntentForPackage(targetPkg)
                            if (launch != null) {
                                launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(launch)
                                result.success(true)
                            } else {
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun getPermissionHealth(): Map<String, Boolean> {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName)
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName)
        }
        val usageAccess = mode == AppOpsManager.MODE_ALLOWED
        val overlayAccess = Settings.canDrawOverlays(this)

        val am = getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        val enabledServices = am.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
        val accessibilityService = enabledServices.any {
            it.resolveInfo.serviceInfo.packageName == packageName
        }

        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        val batteryExempt = pm.isIgnoringBatteryOptimizations(packageName)

        val notificationsAllowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            true
        }

        return mapOf(
            "usageAccess" to usageAccess,
            "overlayAccess" to overlayAccess,
            "accessibilityService" to accessibilityService,
            "batteryOptimizationExempt" to batteryExempt,
            "notificationsAllowed" to notificationsAllowed
        )
    }

    private fun queryInstalledApps(): List<Map<String, Any?>> {
        val pm = packageManager
        val apps = pm.getInstalledApplications(PackageManager.GET_META_DATA)
        val results = mutableListOf<Map<String, Any?>>()
        for (appInfo in apps) {
            if (appInfo.packageName == packageName) continue
            val launchIntent = pm.getLaunchIntentForPackage(appInfo.packageName) ?: continue
            val label = pm.getApplicationLabel(appInfo).toString()
            val category = classifyAppCategory(appInfo, label)
            val iconB64 = drawableToBase64(pm.getApplicationIcon(appInfo))
            results.add(
                mapOf(
                    "packageName" to appInfo.packageName,
                    "appName" to label,
                    "category" to category,
                    "iconBase64" to iconB64
                )
            )
        }
        return results.sortedBy { (it["appName"] as String).lowercase() }
    }

    private fun classifyAppCategory(info: ApplicationInfo, label: String): String {
        val pkg = info.packageName.lowercase()
        val lower = label.lowercase()
        return when {
            pkg.contains("pay") || pkg.contains("paisa") || pkg.contains("phonepe") ||
                pkg.contains("bank") || lower.contains("upi") || lower.contains("wallet") -> "Finance/UPI"
            pkg.contains("whatsapp") || pkg.contains("instagram") || pkg.contains("telegram") ||
                pkg.contains("snapchat") || pkg.contains("facebook") -> "Social"
            pkg.contains("dialer") || pkg.contains("contacts") || pkg.contains("maps") ||
                lower.contains("phone") || lower.contains("health") -> "Emergency"
            pkg.contains("photos") || pkg.contains("gallery") || pkg.contains("youtube") -> "Media"
            else -> "Work"
        }
    }

    private fun drawableToBase64(drawable: Drawable): String? {
        return try {
            val bmp = Bitmap.createBitmap(72, 72, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            drawable.setBounds(0, 0, canvas.width, canvas.height)
            drawable.draw(canvas)
            val out = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.PNG, 85, out)
            Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
        } catch (_: Exception) {
            null
        }
    }
}
