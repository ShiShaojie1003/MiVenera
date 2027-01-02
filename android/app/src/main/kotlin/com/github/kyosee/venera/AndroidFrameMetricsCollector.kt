package io.github.kyosee.venera

import android.app.Activity
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.FrameMetrics
import android.view.Window

/**
 * Optional Android jank diagnostics. The listener is only registered while
 * Flutter asks for diagnostics, so normal runs pay no per-frame cost.
 */
class AndroidFrameMetricsCollector(private val activity: Activity) {
    private val handler = Handler(Looper.getMainLooper())
    private var listening = false
    private var frameCount = 0L
    private var jankyFrames = 0L
    private var janky2xFrames = 0L
    private var totalDurationNanos = 0L
    private var maxTotalDurationNanos = 0L
    private var lastIntendedVsyncNanos = 0L
    private var lastVsyncNanos = 0L
    private var peakMemoryBytes = 0L
    private var refreshRate = 60f

    private val listener = Window.OnFrameMetricsAvailableListener { _, metrics, _ ->
        val total = metrics.getMetric(FrameMetrics.TOTAL_DURATION)
        val intendedVsync = metrics.getMetric(FrameMetrics.INTENDED_VSYNC_TIMESTAMP)
        val vsync = metrics.getMetric(FrameMetrics.VSYNC_TIMESTAMP)
        frameCount++
        totalDurationNanos += total
        if (total > maxTotalDurationNanos) maxTotalDurationNanos = total
        lastIntendedVsyncNanos = intendedVsync
        lastVsyncNanos = vsync
        val budgetNanos = (1_000_000_000.0 / refreshRate.coerceAtLeast(30f)).toLong()
        if (total > budgetNanos) jankyFrames++
        if (total > budgetNanos * 2) janky2xFrames++
        if (frameCount % 15L == 0L) {
            val used = runtimeMemoryBytes()
            if (used > peakMemoryBytes) peakMemoryBytes = used
        }
    }

    fun setEnabled(enabled: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return false
        return runCatching {
            if (enabled == listening) return listening
            val window = activity.window
            if (enabled) {
                refreshRate = currentRefreshRate()
                window.addOnFrameMetricsAvailableListener(listener, handler)
                listening = true
            } else {
                window.removeOnFrameMetricsAvailableListener(listener)
                listening = false
            }
            listening
        }.getOrDefault(false)
    }

    fun snapshot(reset: Boolean): Map<String, Any> {
        val currentMemory = runtimeMemoryBytes()
        if (currentMemory > peakMemoryBytes) peakMemoryBytes = currentMemory
        val runtime = Runtime.getRuntime()
        val result = mapOf(
            "supported" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N),
            "enabled" to listening,
            "frameCount" to frameCount,
            "jankyFrames" to jankyFrames,
            "janky2xFrames" to janky2xFrames,
            "avgTotalDurationMs" to if (frameCount > 0) {
                (totalDurationNanos / frameCount) / 1_000_000.0
            } else 0.0,
            "maxTotalDurationMs" to maxTotalDurationNanos / 1_000_000.0,
            "lastIntendedVsyncNs" to lastIntendedVsyncNanos,
            "lastVsyncNs" to lastVsyncNanos,
            "currentMemoryBytes" to currentMemory,
            "peakMemoryBytes" to peakMemoryBytes,
            "maxMemoryBytes" to runtime.maxMemory(),
            "refreshRate" to refreshRate,
        )
        if (reset) resetCounters()
        return result
    }

    fun dispose() {
        if (listening) {
            runCatching {
                activity.window.removeOnFrameMetricsAvailableListener(listener)
            }
        }
        listening = false
    }

    private fun resetCounters() {
        frameCount = 0L
        jankyFrames = 0L
        janky2xFrames = 0L
        totalDurationNanos = 0L
        maxTotalDurationNanos = 0L
        lastIntendedVsyncNanos = 0L
        lastVsyncNanos = 0L
        peakMemoryBytes = runtimeMemoryBytes()
    }

    private fun runtimeMemoryBytes(): Long {
        val runtime = Runtime.getRuntime()
        return runtime.totalMemory() - runtime.freeMemory()
    }

    private fun currentRefreshRate(): Float {
        val display = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            activity.display
        } else {
            @Suppress("DEPRECATION") activity.windowManager.defaultDisplay
        }
        return display?.refreshRate ?: 60f
    }
}
