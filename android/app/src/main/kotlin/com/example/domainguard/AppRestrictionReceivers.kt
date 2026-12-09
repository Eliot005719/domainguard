package com.example.domainguard

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

class AppRestrictionExpiryReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        try {
            ApplicationBlockingRuntime.manager(context).restoreAfterRestartOrBoot()
        } catch (error: Exception) {
            Log.e(TAG, "Failed to process application restriction expiry", error)
        }
    }

    private companion object {
        const val TAG = "DomainGuardAppBlocking"
    }
}

class AppRestrictionBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action !in setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED)) {
            return
        }
        try {
            ApplicationBlockingRuntime.manager(context).restoreAfterRestartOrBoot()
        } catch (error: Exception) {
            Log.e(TAG, "Failed to restore application restrictions after restart", error)
        }
    }

    private companion object {
        const val TAG = "DomainGuardAppBlocking"
    }
}
