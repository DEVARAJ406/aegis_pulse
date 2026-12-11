package com.aegispulse.zeroauth

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

object AegisTelemetryBus {
    private val mainHandler = Handler(Looper.getMainLooper())
    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    fun attach(sink: EventChannel.EventSink?) {
        eventSink = sink
    }

    fun detach() {
        eventSink = null
    }

    fun emit(payload: Map<String, Any>) {
        val sink = eventSink ?: return
        mainHandler.post {
            try {
                sink.success(payload)
            } catch (_: Exception) {
                // Ignore if Flutter engine detached
            }
        }
    }
}
