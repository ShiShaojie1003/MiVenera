package io.github.kyosee.venera

import android.content.Context

/**
 * Optional Xiaomi developer-protocol discovery.
 *
 * This adapter intentionally does not embed MiPush/Account/CloudKit jars or
 * credentials. The open-source build reports whether a compatible SDK was
 * supplied by a product flavor and lets Flutter keep using local Android
 * fallbacks when it was not. A flavor that supplies the official SDK can
 * implement registration and callbacks behind this same channel.
 */
class XiaomiCapabilityAdapter(private val context: Context) {
    fun get(): Map<String, Any> = mapOf(
        "miPushSdkPresent" to isMiPushSdkPresent(),
        "xiaomiAccountSdkPresent" to isClassPresent(
            "com.xiaomi.accountsdk.account.XMPassport",
        ),
        "cloudKitSdkPresent" to isClassPresent(
            "com.xiaomi.micloudsdk.request.utils.Request",
        ),
        "credentialsConfigured" to false,
        "requiresDeveloperAccount" to true,
        "usesFallback" to true,
    )

    companion object {
        fun isMiPushSdkPresent(): Boolean = isClassPresent(
            "com.xiaomi.mipush.sdk.MiPushClient",
        )

        private fun isClassPresent(className: String): Boolean =
            runCatching { Class.forName(className) }.isSuccess
    }
}
