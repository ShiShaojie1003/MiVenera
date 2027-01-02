package io.github.kyosee.venera

import android.app.Activity
import android.os.Build
import android.view.Display
import android.view.Window
import android.view.WindowManager

/** Android-only capability queries and frame-rate hints used by Flutter. */
class AndroidPlatformCapabilities(private val activity: Activity) {
    fun get(): Map<String, Any> {
        val display = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            activity.display
        } else {
            @Suppress("DEPRECATION") activity.windowManager.defaultDisplay
        }
        val refreshRate = display?.refreshRate ?: 60f
        return mapOf(
            "sdkInt" to Build.VERSION.SDK_INT,
            "manufacturer" to Build.MANUFACTURER,
            "brand" to Build.BRAND,
            "model" to Build.MODEL,
            "refreshRate" to refreshRate,
            "supportsPredictiveBack" to (Build.VERSION.SDK_INT >= 33),
            "supportsEdgeToEdge" to (Build.VERSION.SDK_INT >= 30),
            "supportsWindowFrameRate" to (Build.VERSION.SDK_INT >= 35),
            "supportsSetFrameRate" to (Build.VERSION.SDK_INT >= 35),
            "supportsFrameMetrics" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N),
            "supportsNativeSharedViewFallback" to true,
            "sharedViewKitPresent" to SharedViewKitReflection.isPresent(),
            "miPushSdkPresent" to XiaomiCapabilityAdapter.isMiPushSdkPresent(),
        )
    }

    /**
     * Hint the Android compositor to keep the window at the panel refresh
     * rate during interactive shared-element transitions. It is only a hint,
     * so it remains safe on ROMs that ignore preferred refresh rates.
     */
    fun requestAnimationRefreshRate(rate: Float?): Boolean {
        val requested = rate ?: currentRefreshRate()
        if (!requested.isFinite() || requested <= 0f) return false
        if (activity.isFinishing || activity.isDestroyed) return false
        return runCatching {
            val window = activity.window
            if (Build.VERSION.SDK_INT >= 35) {
                // Android 15+: dedicated per-view frame-rate request on the
                // decor view's root surface.
                window.decorView.setRequestedFrameRate(requested)
            } else {
                // API 24–34: best-effort display-mode hint on the window. It is
                // ignored by ROMs that pin a fixed mode.
                @Suppress("DEPRECATION")
                window.attributes = window.attributes.apply { preferredRefreshRate = requested }
            }
            true
        }.getOrDefault(false)
    }

    private fun currentRefreshRate(): Float {
        val display: Display? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            activity.display
        } else {
            @Suppress("DEPRECATION") activity.windowManager.defaultDisplay
        }
        return display?.refreshRate ?: 60f
    }
}

/** Reflection only. No vendor classes are loaded as a compile-time dependency. */
object SharedViewKitReflection {
    private val candidateClasses = listOf(
        "com.xiaomi.sharedview.SharedViewKit",
        "com.miui.sharedview.SharedViewKit",
        "com.gsa.sharedview.SharedViewKit",
    )

    fun isPresent(): Boolean = candidateClasses.any { className ->
        runCatching { Class.forName(className) }.isSuccess
    }
}
