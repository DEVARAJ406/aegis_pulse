package com.aegispulse.zeroauth

import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.os.Build

object AppMonitorManager {
    private var lastKnownPackage: String? = null

    fun getForegroundPackageName(context: Context): String? {
        val usm = context.getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager
            ?: return lastKnownPackage
        val end = System.currentTimeMillis()
        val begin = end - 10_000L
        val events = usm.queryEvents(begin, end)
        val event = UsageEvents.Event()
        var latestPackage: String? = null
        var latestTimestamp = 0L

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val isForegroundEvent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                event.eventType == UsageEvents.Event.ACTIVITY_RESUMED
            } else {
                @Suppress("DEPRECATION")
                event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND
            }
            if (isForegroundEvent && event.timeStamp >= latestTimestamp) {
                latestTimestamp = event.timeStamp
                latestPackage = event.packageName
            }
        }
        if (latestPackage != null) {
            lastKnownPackage = latestPackage
        }
        return lastKnownPackage
    }

    fun shouldBlockPackage(context: Context, packageName: String?): Boolean {
        if (packageName.isNullOrEmpty()) return false
        // Never lock AegisPulse itself or Android system UI / launchers / IMEs
        if (packageName == context.packageName ||
            packageName == "com.android.systemui" ||
            packageName.contains("inputmethod") ||
            packageName.contains("launcher")
        ) {
            return false
        }

        val state = AegisPreferencesBridge.getSecurityState(context)
        val guarded = AegisPreferencesBridge.getGuardedPackages(context)
        val emergencyAllowed = AegisPreferencesBridge.getEmergencyPackages(context)

        return when (state) {
            "TRUSTED_GUEST_MODE" -> false
            "EMERGENCY_MODE" -> {
                val isSystemEmergency = packageName.contains("dialer") ||
                    packageName.contains("contacts") ||
                    packageName.contains("emergency")
                !isSystemEmergency && !emergencyAllowed.contains(packageName) && guarded.contains(packageName)
            }
            "STEP_UP_LOCKED" -> guarded.contains(packageName)
            else -> {
                val trust = AegisPreferencesBridge.getTrustScore(context)
                trust < 45.0 && guarded.contains(packageName)
            }
        }
    }
}
