package com.aegispulse.zeroauth

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent
import kotlin.math.abs

/**
 * Privacy-strict system interaction observer.
 *
 * Captures ONLY numerical timing deltas (flight intervals, backspace flag, scroll velocity,
 * tap timing). Explicitly ignores password fields and never reads event text or screen content.
 */
class AegisAccessibilityService : AccessibilityService() {
    private var lastKeystrokeTimestamp = 0L
    private var lastScrollTimestamp = 0L
    private var lastClickTimestamp = 0L

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val pkg = event.packageName?.toString() ?: return
        if (pkg == packageName) return

        // Hard privacy rule: never inspect password fields
        if (event.isPassword || event.source?.isPassword == true) {
            return
        }

        val now = System.currentTimeMillis()
        when (event.eventType) {
            AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED -> {
                val flight = if (lastKeystrokeTimestamp > 0L) now - lastKeystrokeTimestamp else 0L
                lastKeystrokeTimestamp = now
                // Numerical counts only (event.text is never accessed)
                val isBackspace = event.removedCount > event.addedCount
                if (flight in 20L..1500L) {
                    AegisTelemetryBus.emit(
                        mapOf(
                            "type" to "keystroke_timing",
                            "flightMs" to flight.toDouble(),
                            "isBackspace" to isBackspace
                        )
                    )
                }
            }
            AccessibilityEvent.TYPE_VIEW_SCROLLED -> {
                val dt = if (lastScrollTimestamp > 0L) now - lastScrollTimestamp else 250L
                lastScrollTimestamp = now
                if (dt > 10L) {
                    val delta = abs(event.scrollDeltaY).coerceAtLeast(24)
                    val velocity = (delta.toDouble() / (dt.toDouble() / 1000.0)).coerceIn(80.0, 3200.0)
                    AegisTelemetryBus.emit(
                        mapOf(
                            "type" to "scroll_timing",
                            "velocity" to velocity
                        )
                    )
                }
            }
            AccessibilityEvent.TYPE_VIEW_CLICKED -> {
                val interval = if (lastClickTimestamp > 0L) now - lastClickTimestamp else 110L
                lastClickTimestamp = now
                AegisTelemetryBus.emit(
                    mapOf(
                        "type" to "tap_timing",
                        "durationMs" to interval.coerceIn(35L, 260L).toDouble()
                    )
                )
            }
        }
    }

    override fun onInterrupt() {
        // No persistent state held
    }
}
