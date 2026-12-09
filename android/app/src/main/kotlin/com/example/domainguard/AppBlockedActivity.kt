package com.example.domainguard

import android.app.Activity
import android.app.AlertDialog
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import java.text.DateFormat
import java.util.Date
import java.util.Locale

class AppBlockedActivity : Activity() {
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var restrictionId: String
    private var restriction: RestrictedApplication? = null
    private lateinit var applicationName: TextView
    private lateinit var remainingTime: TextView
    private lateinit var expirationTime: TextView

    private val countdown = object : Runnable {
        override fun run() {
            val current = restriction
            if (current == null) {
                finish()
                return
            }
            val remaining = current.remainingMillis(System.currentTimeMillis())
            if (remaining <= 0L) {
                ApplicationBlockingRuntime.manager(this@AppBlockedActivity)
                    .restoreAfterRestartOrBoot()
                finish()
                return
            }
            remainingTime.text = formatRemaining(remaining)
            handler.postDelayed(this, COUNTDOWN_REFRESH_MS)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        restrictionId = intent.getStringExtra(EXTRA_RESTRICTION_ID).orEmpty()
        if (restrictionId.isBlank()) {
            finish()
            return
        }
        restriction = findCurrentRestriction()
        if (restriction == null) {
            finish()
            return
        }
        createContent()
        updateRestrictionDetails()
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        restrictionId = intent.getStringExtra(EXTRA_RESTRICTION_ID).orEmpty()
        restriction = findCurrentRestriction()
        updateRestrictionDetails()
    }

    override fun onResume() {
        super.onResume()
        ApplicationBlockingRuntime.markBlockingScreenVisible(true)
        ApplicationBlockingRuntime.cancelBlockingScreenLaunch()
        handler.removeCallbacks(countdown)
        handler.post(countdown)
    }

    override fun onStop() {
        ApplicationBlockingRuntime.markBlockingScreenVisible(false)
        super.onStop()
    }

    override fun onDestroy() {
        handler.removeCallbacks(countdown)
        ApplicationBlockingRuntime.markBlockingScreenVisible(false)
        super.onDestroy()
    }

    private fun createContent() {
        val background = Color.rgb(244, 242, 237)
        val ink = Color.rgb(23, 23, 23)
        val secondaryInk = Color.rgb(101, 101, 101)
        val card = Color.rgb(250, 249, 246)
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(24), dp(28), dp(24), dp(28))
            setBackgroundColor(background)
        }

        val brand = TextView(this).apply {
            text = "DOMAIN\nGUARD"
            gravity = Gravity.CENTER
            textSize = 14f
            letterSpacing = 0.12f
            setTextColor(ink)
        }
        root.addView(brand, centeredLayoutParams())

        applicationName = TextView(this).apply {
            gravity = Gravity.CENTER
            textSize = 26f
            setTextColor(ink)
            setPadding(0, dp(28), 0, dp(8))
        }
        root.addView(applicationName, centeredLayoutParams())

        val explanation = TextView(this).apply {
            text = "This application is restricted until the timer expires."
            gravity = Gravity.CENTER
            textSize = 15f
            setTextColor(secondaryInk)
        }
        root.addView(explanation, centeredLayoutParams())

        remainingTime = TextView(this).apply {
            gravity = Gravity.CENTER
            textSize = 38f
            typeface = android.graphics.Typeface.MONOSPACE
            setTextColor(ink)
            setPadding(0, dp(26), 0, dp(4))
        }
        root.addView(remainingTime, centeredLayoutParams())

        expirationTime = TextView(this).apply {
            gravity = Gravity.CENTER
            textSize = 13f
            setTextColor(secondaryInk)
            setPadding(0, 0, 0, dp(28))
        }
        root.addView(expirationTime, centeredLayoutParams())

        val recovery = Button(this).apply {
            text = "Emergency recovery"
            isAllCaps = false
            setTextColor(ink)
            setBackgroundColor(card)
            setOnClickListener { confirmEmergencyRecovery() }
        }
        root.addView(
            recovery,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(52),
            ),
        )
        setContentView(root)
    }

    private fun updateRestrictionDetails() {
        val restriction = this.restriction
        if (restriction == null) {
            finish()
            return
        }
        applicationName.text = restriction.appName
        expirationTime.text = "Available after ${DateFormat.getDateTimeInstance(
            DateFormat.MEDIUM,
            DateFormat.SHORT,
        ).format(Date(restriction.expiresAtEpochMillis))}"
    }

    private fun confirmEmergencyRecovery() {
        val restriction = this.restriction ?: run {
            finish()
            return
        }
        AlertDialog.Builder(this)
            .setTitle("Emergency recovery")
            .setMessage(
                "This will immediately end the restriction for ${restriction.appName}. " +
                    "The recovery action will be saved in the restriction history.",
            )
            .setNegativeButton("Keep restriction", null)
            .setPositiveButton("Recover now") { _, _ ->
                val recovered = ApplicationBlockingRuntime.manager(this)
                    .emergencyRecover(restriction.id)
                if (recovered != null) finish()
            }
            .show()
    }

    private fun findCurrentRestriction(): RestrictedApplication? {
        if (!::restrictionId.isInitialized || restrictionId.isBlank()) return null
        return ApplicationBlockingRuntime.manager(this)
            .restrictions()
            .firstOrNull { it.id == restrictionId && it.isActiveAt(System.currentTimeMillis()) }
    }

    private fun centeredLayoutParams() = LinearLayout.LayoutParams(
        ViewGroup.LayoutParams.MATCH_PARENT,
        ViewGroup.LayoutParams.WRAP_CONTENT,
    )

    private fun formatRemaining(milliseconds: Long): String {
        val totalSeconds = (milliseconds + 999L) / 1000L
        val hours = totalSeconds / 3600L
        val minutes = (totalSeconds % 3600L) / 60L
        val seconds = totalSeconds % 60L
        return String.format(Locale.ROOT, "%02d:%02d:%02d", hours, minutes, seconds)
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    companion object {
        const val EXTRA_RESTRICTION_ID = "restriction_id"
        private const val COUNTDOWN_REFRESH_MS = 1000L
    }
}
