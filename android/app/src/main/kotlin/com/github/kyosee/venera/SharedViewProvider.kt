package io.github.kyosee.venera

import android.app.Activity

/**
 * Native shared-view provider contract.
 *
 * The dependency-free [NativeFallbackSharedViewProvider] always ships with the
 * app. A product flavor that receives a documented vendor SDK can implement
 * [VendorSharedViewProvider] behind the same contract; when it is unavailable
 * or declines a request, [AndroidSharedViewRouter] falls back to the native
 * implementation.
 */
interface SharedViewProvider {
    fun isAvailable(): Boolean
    fun open(options: Map<*, *>): Boolean
    fun updateProgress(id: String, progress: Float): Boolean
    fun finish(id: String, durationMs: Long): Boolean
    fun cancel(id: String, durationMs: Long): Boolean
    fun close(id: String)
}

/** Dependency-free implementation built on [AndroidSharedViewHost]. */
class NativeFallbackSharedViewProvider(activity: Activity) : SharedViewProvider {
    private val host = AndroidSharedViewHost(activity)

    override fun isAvailable(): Boolean = true

    override fun open(options: Map<*, *>): Boolean = host.open(options)

    override fun updateProgress(id: String, progress: Float): Boolean =
        host.updateProgress(id, progress)

    override fun finish(id: String, durationMs: Long): Boolean =
        host.finish(id, durationMs)

    override fun cancel(id: String, durationMs: Long): Boolean =
        host.cancel(id, durationMs)

    override fun close(id: String) = host.close(id)

    fun closeAll() = host.close()
}

/**
 * Placeholder for an official vendor SharedView SDK.
 *
 * The open-source build has no documented vendor SDK API, so this provider
 * never invents class or method names and never reports success. It only
 * reports whether compatible SDK classes are present; every request declines
 * and the router falls back to [NativeFallbackSharedViewProvider].
 */
class VendorSharedViewProvider : SharedViewProvider {
    override fun isAvailable(): Boolean = SharedViewKitReflection.isPresent()

    override fun open(options: Map<*, *>): Boolean = false
    override fun updateProgress(id: String, progress: Float): Boolean = false
    override fun finish(id: String, durationMs: Long): Boolean = false
    override fun cancel(id: String, durationMs: Long): Boolean = false
    override fun close(id: String) {}
}

/**
 * Runtime provider selection for the shared-view channel.
 *
 * Release builds keep the vendor provider disabled; debug builds may opt in
 * through the `configure` channel call. Any vendor failure falls back to the
 * native host for the same transaction.
 */
class AndroidSharedViewRouter(activity: Activity) {
    private val fallback = NativeFallbackSharedViewProvider(activity)
    private val vendor = VendorSharedViewProvider()

    @Volatile
    private var backend: String = "native_fallback"

    @Volatile
    private var enableVendorSdk: Boolean = false

    private var activeProvider: SharedViewProvider? = null
    private var activeId: String? = null

    fun configure(backend: String?, enableVendorSdk: Boolean) {
        if (backend != null) this.backend = backend
        this.enableVendorSdk = enableVendorSdk
    }

    private fun preferredProvider(): SharedViewProvider {
        if (enableVendorSdk && backend == "vendor_shared_view" && vendor.isAvailable()) {
            return vendor
        }
        return fallback
    }

    fun isAvailable(): Boolean = fallback.isAvailable()

    fun activeProviderName(): String = when (activeProvider ?: preferredProvider()) {
        vendor -> "vendor_shared_view"
        else -> "native_fallback"
    }

    fun isVendorSdkEnabled(): Boolean = enableVendorSdk

    fun open(options: Map<*, *>): Boolean {
        val preferred = preferredProvider()
        if (preferred !== fallback && preferred.open(options)) {
            activeProvider = preferred
            activeId = options["id"] as? String
            return true
        }
        val ok = fallback.open(options)
        activeProvider = if (ok) fallback else null
        activeId = if (ok) options["id"] as? String else null
        return ok
    }

    fun updateProgress(id: String?, progress: Float): Boolean {
        if (id == null) return false
        val provider = activeProvider ?: return false
        return provider.updateProgress(id, progress)
    }

    fun finish(id: String?, durationMs: Long): Boolean {
        if (id == null) return false
        val provider = activeProvider ?: return false
        return provider.finish(id, durationMs)
    }

    fun cancel(id: String?, durationMs: Long): Boolean {
        if (id == null) return false
        val provider = activeProvider ?: return false
        return provider.cancel(id, durationMs)
    }

    fun close(id: String?) {
        if (id == null) {
            closeAll()
            return
        }
        activeProvider?.close(id)
        if (activeId != null && activeId != id) return
        activeProvider = null
        activeId = null
    }

    fun closeAll() {
        activeProvider = null
        activeId = null
        fallback.closeAll()
    }
}
