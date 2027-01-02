package io.github.kyosee.venera

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.app.Activity
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Outline
import android.graphics.RectF
import android.os.Build
import android.os.Looper
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.view.animation.PathInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * A small, dependency-free Android shared-view host.
 *
 * It is deliberately independent from the optional Gold Alliance/SharedView
 * SDK, so no developer account or vendor jar is required to build or run the
 * app. A grouped [SharedViewProvider] can replace it later through the same
 * protocol. All rectangles are expected in physical pixels relative to the
 * Android content view; Flutter converts its logical coordinates before
 * sending them.
 *
 * Only one overlay transaction is active at a time. Every call carries the
 * transaction id; stale ids are ignored so an outgoing route can never dismiss
 * a newer transition.
 */
class AndroidSharedViewHost(private val activity: Activity) {
    private var overlay: FrameLayout? = null
    private var imageView: ImageView? = null
    private var bitmap: Bitmap? = null
    private var animator: ValueAnimator? = null
    private var start = RectF()
    private var end = RectF()
    private var startRadius = 0f
    private var endRadius = 0f
    private var currentProgress = 0f
    private var lastProgress = 0f
    private var lastUpdateNanos = 0L
    private var progressVelocity = 0f
    private var removeAfterAnimation = false
    private var activeId: String? = null
    private var fadeOutStart = 1f
    private var fadeOutEnd = 1f
    private var terminalAnimation = false

    val isActive: Boolean
        get() = imageView != null

    val activeTransactionId: String?
        get() = activeId

    /** Last interactive progress (0..1) and velocity in progress units/s. */
    val lastInteractiveProgress: Float
        get() = lastProgress

    val lastInteractiveVelocity: Float
        get() = progressVelocity

    fun open(arguments: Map<*, *>): Boolean {
        val id = arguments["id"] as? String
        if (id.isNullOrEmpty()) return false
        // MethodChannel handlers run on the platform main thread. When a
        // caller hops here from another thread, report false so Flutter keeps
        // its own transition instead of waiting on an asynchronous overlay.
        if (Looper.myLooper() != Looper.getMainLooper()) return false
        openOnMain(id, arguments)
        return isActive && activeId == id
    }

    fun updateProgress(id: String, progress: Float): Boolean {
        if (id != activeId) return false
        runOnUiThread {
            if (activeId != id || imageView == null || terminalAnimation) {
                return@runOnUiThread
            }
            val now = System.nanoTime()
            val value = progress.coerceIn(0f, 1f)
            if (lastUpdateNanos > 0L) {
                val dt = (now - lastUpdateNanos) / 1_000_000_000.0
                if (dt > 0.0001 && dt < 0.5) {
                    progressVelocity = ((value - lastProgress) / dt).toFloat()
                }
            }
            lastProgress = value
            lastUpdateNanos = now
            // A new interactive sample takes over from any finish/cancel tail
            // animation, so a later animation end must not remove the overlay.
            removeAfterAnimation = false
            terminalAnimation = false
            val running = animator
            animator = null
            running?.cancel()
            applyProgress(value)
        }
        return activeId == id
    }

    fun finish(id: String, durationMs: Long = 220L): Boolean {
        if (id != activeId) return false
        runOnUiThread {
            if (activeId != id || imageView == null) return@runOnUiThread
            terminalAnimation = true
            animateTo(1f, durationMs, remove = true)
        }
        return activeId == id
    }

    fun cancel(id: String, durationMs: Long = 180L): Boolean {
        if (id != activeId) return false
        runOnUiThread {
            if (activeId != id || imageView == null) return@runOnUiThread
            terminalAnimation = true
            animateTo(0f, durationMs, remove = true)
        }
        return activeId == id
    }

    fun close(id: String) {
        runOnUiThread {
            if (activeId == null || activeId == id) removeOverlay()
        }
    }

    fun close() {
        runOnUiThread { removeOverlay() }
    }

    private fun openOnMain(id: String, arguments: Map<*, *>) {
        removeOverlay()
        val content = activity.findViewById<ViewGroup>(android.R.id.content) ?: return
        start = readRect(arguments["startRect"])
        end = readRect(arguments["endRect"])
        if (start.width() <= 0f || start.height() <= 0f ||
            end.width() <= 0f || end.height() <= 0f
        ) return
        startRadius = readNumber(arguments["startRadius"], 8f)
        endRadius = readNumber(arguments["endRadius"], startRadius)
        currentProgress = readNumber(arguments["progress"], 0f).coerceIn(0f, 1f)
        lastProgress = currentProgress
        lastUpdateNanos = 0L
        progressVelocity = 0f
        fadeOutStart = readNumber(arguments["fadeOutStart"], 1f)
        fadeOutEnd = readNumber(arguments["fadeOutEnd"], 1f)

        var decoded: Bitmap? = null
        val imageBytes = arguments["imageBytes"] as? ByteArray
        if (imageBytes != null && imageBytes.isNotEmpty()) {
            decoded = runCatching {
                BitmapFactory.decodeByteArray(imageBytes, 0, imageBytes.size)
            }.getOrNull()
            // Corrupt image bytes: leave the overlay unmounted so Flutter's
            // own Hero keeps painting the cover instead of showing a hole.
            if (decoded == null) return
        }

        val root = FrameLayout(activity).apply {
            setBackgroundColor(Color.TRANSPARENT)
            clipChildren = false
            clipToPadding = false
        }
        val image = ImageView(activity).apply {
            // Keep the picture's aspect ratio. Use CENTER_CROP only when the
            // source and destination rectangles agree on aspect ratio (the
            // cover is already being crop-filled there); otherwise FIT_CENTER
            // avoids any non-uniform scaling.
            val startAspect = start.width() / start.height()
            val endAspect = end.width() / end.height()
            val aspectDelta = abs(startAspect - endAspect)
            val aspectBase = max(startAspect, endAspect)
            scaleType = if (aspectDelta <= aspectBase * 0.01f) {
                ImageView.ScaleType.CENTER_CROP
            } else {
                ImageView.ScaleType.FIT_CENTER
            }
            setBackgroundColor(readColor(arguments["backgroundColor"], Color.TRANSPARENT))
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            if (decoded != null) setImageBitmap(decoded)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                outlineProvider = RoundedOutlineProvider()
                clipToOutline = true
            }
        }
        root.addView(image, FrameLayout.LayoutParams(1, 1))
        content.addView(root, FrameLayout.LayoutParams(-1, -1))
        overlay = root
        imageView = image
        bitmap = decoded
        activeId = id
        terminalAnimation = false
        applyProgress(currentProgress)
        val animate = arguments["animate"] as? Boolean ?: true
        if (animate && currentProgress < 1f) {
            animateTo(1f, readNumber(arguments["durationMs"], 360f).toLong(), remove = false)
        }
    }

    private fun animateTo(target: Float, durationMs: Long, remove: Boolean) {
        val running = animator
        animator = null
        running?.cancel()
        removeAfterAnimation = remove
        val from = currentProgress
        if (abs(target - from) < 0.001f) {
            applyProgress(target)
            if (remove) removeOverlay()
            return
        }
        val animation = ValueAnimator.ofFloat(from, target).apply {
            duration = durationMs.coerceIn(80L, 900L)
            interpolator = PathInterpolator(0.22f, 1f, 0.36f, 1f)
            addUpdateListener { value -> applyProgress(value.animatedValue as Float) }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    if (removeAfterAnimation && abs(currentProgress - target) < 0.01f) {
                        removeOverlay()
                    }
                }
            })
        }
        animator = animation
        animation.start()
    }

    private fun applyProgress(value: Float) {
        val progress = value.coerceIn(0f, 1f)
        currentProgress = progress
        val image = imageView ?: return
        val frame = RectF(
            lerp(start.left, end.left, progress),
            lerp(start.top, end.top, progress),
            lerp(start.right, end.right, progress),
            lerp(start.bottom, end.bottom, progress),
        )
        val params = image.layoutParams as FrameLayout.LayoutParams
        params.width = frame.width().roundToInt().coerceAtLeast(1)
        params.height = frame.height().roundToInt().coerceAtLeast(1)
        params.leftMargin = frame.left.roundToInt()
        params.topMargin = frame.top.roundToInt()
        image.layoutParams = params
        if (fadeOutEnd > fadeOutStart && fadeOutEnd > 0f) {
            // Cubic fade matching the Flutter reader transition's cover
            // cross-fade: alpha = (1 - t)^3.
            val t = ((progress - fadeOutStart) / (fadeOutEnd - fadeOutStart))
                .coerceIn(0f, 1f)
            val inv = 1f - t
            image.alpha = inv * inv * inv
        } else {
            image.alpha = 1f
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            val radius = lerp(startRadius, endRadius, progress)
            image.tag = radius
            image.invalidateOutline()
        }
    }

    private fun removeOverlay() {
        // Clear the flag before cancelling: ValueAnimator delivers
        // onAnimationEnd for cancels too and must not re-enter removeOverlay.
        removeAfterAnimation = false
        terminalAnimation = false
        val running = animator
        animator = null
        running?.cancel()
        imageView?.setImageDrawable(null)
        bitmap?.let { if (!it.isRecycled) it.recycle() }
        bitmap = null
        (overlay?.parent as? ViewGroup)?.removeView(overlay)
        overlay = null
        imageView = null
        activeId = null
        currentProgress = 0f
        lastProgress = 0f
        lastUpdateNanos = 0L
        progressVelocity = 0f
        fadeOutStart = 1f
        fadeOutEnd = 1f
    }

    private fun readRect(value: Any?): RectF {
        val list = value as? List<*> ?: return RectF()
        if (list.size < 4) return RectF()
        val left = readNumber(list[0], 0f)
        val top = readNumber(list[1], 0f)
        val width = readNumber(list[2], 0f)
        val height = readNumber(list[3], 0f)
        return RectF(left, top, left + width, top + height)
    }

    private fun readNumber(value: Any?, fallback: Float): Float =
        (value as? Number)?.toFloat() ?: fallback

    private fun readColor(value: Any?, fallback: Int): Int =
        (value as? Number)?.toInt() ?: fallback

    private fun lerp(a: Float, b: Float, t: Float): Float = a + (b - a) * t

    private fun runOnUiThread(block: () -> Unit) {
        if (activity.isFinishing || (Build.VERSION.SDK_INT >= 17 && activity.isDestroyed)) return
        if (Looper.myLooper() == Looper.getMainLooper()) block()
        else activity.runOnUiThread(block)
    }

    private inner class RoundedOutlineProvider : ViewOutlineProvider() {
        override fun getOutline(view: View, outline: Outline) {
            val requested = (view.tag as? Number)?.toFloat() ?: startRadius
            val maxRadius = minOf(view.width, view.height) / 2f
            val radius = requested.coerceIn(0f, maxRadius)
            outline.setRoundRect(0, 0, view.width, view.height, radius)
        }
    }
}
