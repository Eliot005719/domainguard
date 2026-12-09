package com.example.domainguard

import android.content.ComponentName
import android.content.Context
import android.provider.Settings

object ApplicationBlockingRuntime {
    @Volatile
    private var restrictionManager: ApplicationRestrictionManager? = null

    @Volatile
    var accessibilityServiceConnected: Boolean = false
        private set

    @Volatile
    var blockingScreenVisible: Boolean = false

    @Volatile
    private var blockingScreenLaunchPending: Boolean = false

    fun manager(context: Context): ApplicationRestrictionManager {
        return restrictionManager ?: synchronized(this) {
            restrictionManager ?: ApplicationRestrictionManager(
                storage = AndroidApplicationRestrictionStorage(context),
                expiryScheduler = AndroidRestrictionExpiryScheduler(context),
                ownPackageName = context.packageName,
            ).also { restrictionManager = it }
        }
    }

    fun setAccessibilityServiceConnected(connected: Boolean) {
        accessibilityServiceConnected = connected
    }

    @Synchronized
    fun beginBlockingScreenLaunch(): Boolean {
        if (blockingScreenVisible || blockingScreenLaunchPending) return false
        blockingScreenLaunchPending = true
        return true
    }

    @Synchronized
    fun cancelBlockingScreenLaunch() {
        blockingScreenLaunchPending = false
    }

    @Synchronized
    fun markBlockingScreenVisible(visible: Boolean) {
        blockingScreenVisible = visible
        if (visible) blockingScreenLaunchPending = false
    }

    fun isAccessibilityServiceEnabled(context: Context): Boolean {
        if (Settings.Secure.getInt(
                context.contentResolver,
                Settings.Secure.ACCESSIBILITY_ENABLED,
                0,
            ) != 1
        ) {
            return false
        }
        val enabledServices = Settings.Secure.getString(
            context.contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ) ?: return false
        val expected = ComponentName(
            context,
            AppBlockingAccessibilityService::class.java,
        ).flattenToString()
        return enabledServices.split(':').any { it.equals(expected, ignoreCase = true) }
    }

    fun status(context: Context): Map<String, Any> = mapOf(
        "accessibilityEnabled" to isAccessibilityServiceEnabled(context),
        "serviceConnected" to accessibilityServiceConnected,
    )
}
