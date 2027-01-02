package com.example.piliplus

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.PowerManager
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/** Observe the activity's display only while the settings screen is subscribed. */
internal class DisplayModeMonitor(private val activity: Activity, messenger: BinaryMessenger) :
    EventChannel.StreamHandler, DisplayManager.DisplayListener {
    private val channel = EventChannel(messenger, "piliplus/display-mode")
    private val manager = activity.getSystemService(DisplayManager::class.java)
    private var sink: EventChannel.EventSink? = null
    private var foreground = false
    private var registered = false
    private var lastMode: Pair<Int, Int>? = null

    private val hints = MethodChannel(messenger, "piliplus/video-rate")
    private val hint = VideoRateHint()
    private val power = activity.getSystemService(PowerManager::class.java)
    private val powerReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = visibilityChanged()
    }

    private fun available() = foreground && !AndroidHelper.isPipMode && power?.isPowerSaveMode != true

    init {
        channel.setStreamHandler(this)
        hints.setMethodCallHandler { call, result ->
            when (call.method) {
                "request" -> result.success(request((call.arguments as? Number)?.toFloat() ?: 0f))
                "release" -> {
                    releaseVideoRate()
                    result.success(true)
                }
                else -> return@setMethodCallHandler result.notImplemented()
            }
        }
    }

    private fun request(hz: Float): Boolean {
        val window = activity.window
        val attrs = window.attributes
        if (!hint.request(hz, attrs.preferredRefreshRate, attrs.preferredDisplayModeId,
                available(), AndroidHelper.isPipMode)) {
            releaseVideoRate()
            return false
        }
        attrs.preferredRefreshRate = hz
        window.attributes = attrs
        return true
    }

    private fun releaseVideoRate() {
        val window = activity.window
        val attrs = window.attributes
        if (!hint.release(attrs.preferredRefreshRate)) return
        attrs.preferredRefreshRate = 0f
        window.attributes = attrs
    }

    fun visibilityChanged() {
        val available = available()
        if (!available) releaseVideoRate()
        hints.invokeMethod("availability", available)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        update()
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        update()
    }

    fun setForeground(value: Boolean) {
        if (value == foreground) return
        foreground = value
        if (value) {
            val filter = IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED)
            if (Build.VERSION.SDK_INT >= 33) {
                activity.registerReceiver(powerReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                activity.registerReceiver(powerReceiver, filter)
            }
        } else {
            activity.unregisterReceiver(powerReceiver)
        }
        visibilityChanged()
        update()
    }

    private fun update() {
        val displays = manager ?: return
        val wanted = foreground && sink != null
        if (wanted == registered) return
        if (wanted) {
            displays.registerDisplayListener(this, Handler(Looper.getMainLooper()))
            registered = true
            publish()
        } else {
            registered = false
            displays.unregisterDisplayListener(this)
            lastMode = null
        }
    }

    private fun publish() {
        if (!registered) return
        val display = activity.window.decorView.display ?: return
        val mode = display.mode
        val key = display.displayId to mode.modeId
        if (key == lastMode) return
        lastMode = key
        sink?.success(mapOf("id" to mode.modeId, "width" to mode.physicalWidth,
            "height" to mode.physicalHeight, "refreshRate" to mode.refreshRate.toDouble()))
    }

    override fun onDisplayChanged(displayId: Int) = publish()
    override fun onDisplayAdded(displayId: Int) = publish()
    override fun onDisplayRemoved(displayId: Int) = publish()

    fun dispose() {
        setForeground(false)
        releaseVideoRate()
        hints.setMethodCallHandler(null)
        onCancel(null)
        channel.setStreamHandler(null)
    }
}
