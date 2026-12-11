package com.aegispulse.zeroauth

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

object SystemOverlayLockManager {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var overlayView: View? = null
    private var enteredCode = StringBuilder()

    fun isShowing(): Boolean = overlayView != null

    fun show(context: Context, reason: String, targetPackage: String? = null) {
        if (!Settings.canDrawOverlays(context)) return
        mainHandler.post {
            if (overlayView != null) return@post
            val wm = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager

            val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            }

            val params = WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.MATCH_PARENT,
                layoutType,
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_FULLSCREEN,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.CENTER
            }

            enteredCode.clear()
            val container = buildLockView(context, reason, targetPackage)
            try {
                wm.addView(container, params)
                overlayView = container
            } catch (_: Exception) {
                overlayView = null
            }
        }
    }

    fun dismiss(context: Context) {
        mainHandler.post {
            val view = overlayView ?: return@post
            val wm = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
            try {
                wm.removeViewImmediate(view)
            } catch (_: Exception) {
                // Already detached
            } finally {
                overlayView = null
                enteredCode.clear()
            }
        }
    }

    private fun buildLockView(context: Context, reason: String, targetPackage: String?): View {
        val root = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#F50B0F17"))
            setPadding(64, 96, 64, 96)
        }

        val badge = TextView(context).apply {
            text = "AEGISPULSE ZERO-DRIFT SHIELD"
            textSize = 12f
            setTextColor(Color.parseColor("#00E5FF"))
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
        }

        val title = TextView(context).apply {
            text = if (targetPackage != null) "Protected App Locked" else "Step-Up Verification Required"
            textSize = 22f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(0, 20, 0, 8)
        }

        val subtitle = TextView(context).apply {
            text = reason
            textSize = 13f
            setTextColor(Color.parseColor("#94A3B8"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, 28)
        }

        val pinDisplay = TextView(context).apply {
            text = "Enter Master PIN / Emergency / Trusted Key"
            textSize = 16f
            setTextColor(Color.parseColor("#E2E8F0"))
            gravity = Gravity.CENTER
            setPadding(24, 24, 24, 24)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#131B29"))
                cornerRadius = 24f
                setStroke(2, Color.parseColor("#1E293B"))
            }
        }

        val statusText = TextView(context).apply {
            text = ""
            textSize = 13f
            setTextColor(Color.parseColor("#EF4444"))
            gravity = Gravity.CENTER
            setPadding(0, 16, 0, 16)
        }

        fun refreshPinDots() {
            val cooldown = AegisPreferencesBridge.getCooldownRemainingSeconds(context)
            if (cooldown > 0) {
                statusText.text = "Cooldown active: retry in ${cooldown}s"
            }
            pinDisplay.text = if (enteredCode.isEmpty()) {
                "Enter Master PIN / Emergency / Trusted Key"
            } else {
                "• ".repeat(enteredCode.length).trim()
            }
        }

        val keypad = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
        }

        val rows = listOf(
            listOf("1", "2", "3"),
            listOf("4", "5", "6"),
            listOf("7", "8", "9"),
            listOf("DEL", "0", "OK")
        )

        for (rowKeys in rows) {
            val rowLayout = LinearLayout(context).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
                setPadding(0, 10, 0, 10)
            }
            for (key in rowKeys) {
                val btn = Button(context).apply {
                    text = key
                    textSize = 16f
                    setTextColor(if (key == "OK") Color.BLACK else Color.WHITE)
                    background = GradientDrawable().apply {
                        setColor(
                            when (key) {
                                "OK" -> Color.parseColor("#00E5FF")
                                "DEL" -> Color.parseColor("#1E293B")
                                else -> Color.parseColor("#131B29")
                            }
                        )
                        cornerRadius = 32f
                    }
                    val lp = LinearLayout.LayoutParams(190, 140).apply {
                        setMargins(12, 6, 12, 6)
                    }
                    layoutParams = lp
                    setOnClickListener {
                        when (key) {
                            "DEL" -> {
                                if (enteredCode.isNotEmpty()) {
                                    enteredCode.deleteCharAt(enteredCode.length - 1)
                                }
                                refreshPinDots()
                            }
                            "OK" -> {
                                when (AegisPreferencesBridge.verifyOverlayCode(context, enteredCode.toString())) {
                                    AegisPreferencesBridge.OverlayAuthResult.OWNER_UNLOCKED,
                                    AegisPreferencesBridge.OverlayAuthResult.EMERGENCY_ACTIVATED,
                                    AegisPreferencesBridge.OverlayAuthResult.TRUSTED_GUEST_ACTIVATED -> {
                                        dismiss(context)
                                    }
                                    AegisPreferencesBridge.OverlayAuthResult.COOLDOWN_ACTIVE -> {
                                        val sec = AegisPreferencesBridge.getCooldownRemainingSeconds(context)
                                        statusText.text = "Too many attempts. Cooldown: ${sec}s"
                                        enteredCode.clear()
                                        refreshPinDots()
                                    }
                                    AegisPreferencesBridge.OverlayAuthResult.INVALID_CODE -> {
                                        statusText.text = "Incorrect PIN or Access Key"
                                        enteredCode.clear()
                                        refreshPinDots()
                                    }
                                }
                            }
                            else -> {
                                if (enteredCode.length < 10) {
                                    enteredCode.append(key)
                                    refreshPinDots()
                                }
                            }
                        }
                    }
                }
                rowLayout.addView(btn)
            }
            keypad.addView(rowLayout)
        }

        val biometricBtn = Button(context).apply {
            text = "Open AegisPulse Biometric Unlock"
            setTextColor(Color.parseColor("#00E5FF"))
            setBackgroundColor(Color.TRANSPARENT)
            setPadding(0, 24, 0, 0)
            setOnClickListener {
                val launch = Intent(context, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    putExtra("fromOverlayUnlock", true)
                }
                context.startActivity(launch)
                dismiss(context)
            }
        }

        root.addView(badge)
        root.addView(title)
        root.addView(subtitle)
        root.addView(pinDisplay)
        root.addView(statusText)
        root.addView(keypad)
        root.addView(biometricBtn)
        return root
    }
}
