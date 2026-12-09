package com.example.domainguard

import android.content.Context

/**
 * Shared thread-safe registry for [PythonEngineBridge] so both [MainActivity]
 * and [DomainGuardVpnService] evaluate against the exact same policy snapshot.
 */
object EngineRegistry {
    @Volatile
    private var bridge: PythonEngineBridge? = null

    @Volatile
    var onSnapshotUpdated: (() -> Unit)? = null

    fun getBridge(context: Context): PythonEngineBridge {
        return bridge ?: synchronized(this) {
            bridge ?: PythonEngineBridge(context.applicationContext).also { bridge = it }
        }
    }
}
