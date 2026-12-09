package com.example.domainguard

import android.accessibilityservice.AccessibilityService
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.content.Intent

class AppBlockingAccessibilityService : AccessibilityService() {
    override fun onServiceConnected() {
        super.onServiceConnected()
        ApplicationBlockingRuntime.setAccessibilityServiceConnected(true)
        try {
            ApplicationBlockingRuntime.manager(this).restoreAfterRestartOrBoot()
        } catch (error: Exception) {
            Log.e(TAG, "Failed to restore application restrictions", error)
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        val foregroundPackage = event?.packageName?.toString()?.takeIf(String::isNotBlank)
            ?: return
        if (foregroundPackage == packageName ||
            event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
        ) {
            return
        }

        try {
            val restriction = ApplicationBlockingRuntime.manager(this)
                .activeRestrictionFor(foregroundPackage) ?: return
            if (!ApplicationBlockingRuntime.beginBlockingScreenLaunch()) return

            val intent = Intent(this, AppBlockedActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP)
                putExtra(AppBlockedActivity.EXTRA_RESTRICTION_ID, restriction.id)
            }
            startActivity(intent)
        } catch (error: Exception) {
            ApplicationBlockingRuntime.cancelBlockingScreenLaunch()
            Log.e(TAG, "Unable to show application restriction screen", error)
        }
    }

    override fun onInterrupt() {
        ApplicationBlockingRuntime.setAccessibilityServiceConnected(false)
    }

    override fun onUnbind(intent: Intent?): Boolean {
        ApplicationBlockingRuntime.setAccessibilityServiceConnected(false)
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        ApplicationBlockingRuntime.setAccessibilityServiceConnected(false)
        super.onDestroy()
    }

    private companion object {
        const val TAG = "DomainGuardAppBlocking"
    }
}
