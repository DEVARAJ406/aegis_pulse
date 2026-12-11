package com.aegispulse.zeroauth

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat

class AegisForegroundService : Service() {
    companion object {
        const val CHANNEL_ID = "aegispulse_shield_channel"
        const val NOTIFICATION_ID = 7041
        private const val POLL_INTERVAL_MS = 1000L
    }

    private val handler = Handler(Looper.getMainLooper())
    private var running = false

    private val pollRunnable = object : Runnable {
        override fun run() {
            if (!running) return
            val activePkg = AppMonitorManager.getForegroundPackageName(this@AegisForegroundService)
            if (AppMonitorManager.shouldBlockPackage(this@AegisForegroundService, activePkg)) {
                val state = AegisPreferencesBridge.getSecurityState(this@AegisForegroundService)
                val reason = if (state == "EMERGENCY_MODE") {
                    "Blocked in Emergency Mode ($activePkg)"
                } else {
                    "Continuous Identity Shield engaged ($activePkg)"
                }
                SystemOverlayLockManager.show(this@AegisForegroundService, reason, activePkg)
            }
            handler.postDelayed(this, POLL_INTERVAL_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        if (!running) {
            running = true
            handler.post(pollRunnable)
        }
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        handler.removeCallbacks(pollRunnable)
        SystemOverlayLockManager.dismiss(this)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "AegisPulse Continuous Shield",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Monitors active guarded apps on-device with zero network transmission."
            }
            val nm = getSystemService(NotificationManager::class.java)
            nm?.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(): Notification {
        val launchIntent = Intent(this, MainActivity::class.java)
        val pending = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val mode = AegisPreferencesBridge.getSecurityState(this)
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("AegisPulse Shield Active")
            .setContentText("Mode: $mode • 100% On-Device Behavioral Guard")
            .setSmallIcon(android.R.drawable.ic_lock_idle_lock)
            .setOngoing(true)
            .setContentIntent(pending)
            .build()
    }
}
