package com.example.domainguard

import java.util.concurrent.ConcurrentLinkedDeque
import java.util.concurrent.atomic.AtomicInteger

/**
 * Thread-safe in-process state & event store shared between [DomainGuardVpnService]
 * and [MainActivity].
 */
object VpnStateRegistry {
    enum class State(val wireValue: String) {
        DISABLED("disabled"),
        PERMISSION_REQUIRED("permission_required"),
        STARTING("starting"),
        PROTECTED("protected"),
        ERROR("error"),
        STOPPED("stopped"),
    }

    @Volatile
    var currentState: State = State.DISABLED

    @Volatile
    var serviceRunning: Boolean = false

    @Volatile
    var lastError: String? = null

    val blockedCount = AtomicInteger(0)
    val allowedCount = AtomicInteger(0)

    private const val MAX_RECENT_EVENTS = 80
    private val recentEvents = ConcurrentLinkedDeque<Map<String, Any?>>()

    @Volatile
    var onStatusChanged: ((Map<String, Any?>) -> Unit)? = null

    @Volatile
    var onDnsEventRecorded: ((Map<String, Any?>) -> Unit)? = null

    fun recordDnsEvent(event: Map<String, Any?>) {
        recentEvents.addFirst(event)
        while (recentEvents.size > MAX_RECENT_EVENTS) {
            recentEvents.pollLast()
        }
        onDnsEventRecorded?.invoke(event)
    }

    fun getRecentEvents(): List<Map<String, Any?>> = recentEvents.toList()

    fun clearEvents() {
        recentEvents.clear()
    }

    fun updateState(
        state: State,
        running: Boolean,
        error: String? = null,
        permissionGranted: Boolean = true,
    ) {
        currentState = state
        serviceRunning = running
        lastError = error
        onStatusChanged?.invoke(statusSnapshot(permissionGranted))
    }

    fun statusSnapshot(permissionGranted: Boolean): Map<String, Any?> = mapOf(
        "state" to currentState.wireValue,
        "permissionGranted" to permissionGranted,
        "serviceRunning" to serviceRunning,
        "error" to lastError,
        "blockedCount" to blockedCount.get(),
        "allowedCount" to allowedCount.get(),
    )
}
