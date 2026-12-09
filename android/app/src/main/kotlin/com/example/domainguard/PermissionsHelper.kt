package com.example.domainguard

import android.content.Context
import android.net.VpnService

/**
 * Checks real Android permission states and opens system settings screens
 * when user-initiated onboarding requests them.
 */
object PermissionsHelper {
    fun getPermissionStatus(context: Context): Map<String, Any> {
        val vpnGranted = try {
            VpnService.prepare(context) == null
        } catch (_: Exception) {
            false
        }

        return mapOf("vpn" to if (vpnGranted) "granted" else "denied")
    }
}
