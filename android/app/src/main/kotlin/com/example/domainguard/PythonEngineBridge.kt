package com.example.domainguard

import android.content.Context
import android.util.Log
import com.chaquo.python.PyObject
import com.chaquo.python.Python
import com.chaquo.python.android.AndroidPlatform
import org.json.JSONArray
import org.json.JSONObject

/** Serializes native payloads through JSON so Python receives real dict/list values. */
class PythonEngineBridge(private val context: Context) {
    private var policyModule: PyObject? = null
    private var jsonModule: PyObject? = null
    private var activeEngine: PyObject? = null

    @Synchronized
    fun initialize(): Map<String, Any?> {
        if (!Python.isStarted()) Python.start(AndroidPlatform(context))
        val python = Python.getInstance()
        policyModule = python.getModule("python_engine.main")
        jsonModule = python.getModule("json")
        Log.i(TAG, "Python policy engine initialized")
        return status()
    }

    @Synchronized
    fun loadPolicySnapshot(snapshot: Map<String, Any?>): Map<String, Any?> {
        ensureInitialized()
        var serializedSnapshot = "<serialization not completed>"
        try {
            serializedSnapshot = JSONObject(snapshot).toString()
            if (BuildConfig.DEBUG) {
                Log.d(TAG, "Serialized policy snapshot: $serializedSnapshot")
            }
            val candidate = module().callAttr(
                "load_policy_snapshot",
                json().callAttr("loads", serializedSnapshot),
            )
            // Assignment only occurs after Python validates the entire snapshot.
            activeEngine = candidate
            Log.i(TAG, "Policy snapshot loaded")
            return status()
        } catch (error: Exception) {
            if (BuildConfig.DEBUG) {
                Log.e(TAG, "Policy snapshot serialization/loading failed: $serializedSnapshot", error)
            } else {
                Log.e(TAG, "Policy snapshot serialization/loading failed", error)
            }
            throw BridgeException("INVALID_SNAPSHOT", "Policy snapshot was rejected: ${error.message ?: "invalid schema"}")
        }
    }

    @Synchronized
    fun evaluateEvent(event: Map<String, Any?>): Map<String, Any?> {
        val engine = activeEngine ?: throw BridgeException("ENGINE_NOT_READY", "Load a policy snapshot before evaluating events")
        try {
            val decision = module().callAttr("evaluate_payload", engine, decodeObject(event))
            return JSONObject(json().callAttr("dumps", decision).toString()).toFlutterMap()
        } catch (error: BridgeException) {
            throw error
        } catch (error: Exception) {
            throw BridgeException("INVALID_EVENT", "Policy event was rejected")
        }
    }

    @Synchronized
    fun status(): Map<String, Any?> = mapOf(
        "pythonStarted" to Python.isStarted(),
        "initialized" to (policyModule != null && jsonModule != null),
        "snapshotLoaded" to (activeEngine != null),
    )

    private fun ensureInitialized() { if (policyModule == null || jsonModule == null) initialize() }
    private fun module(): PyObject = policyModule ?: throw BridgeException("ENGINE_NOT_READY", "Python engine is unavailable")
    private fun json(): PyObject = jsonModule ?: throw BridgeException("ENGINE_NOT_READY", "Python JSON support is unavailable")
    private fun decodeObject(value: Map<String, Any?>): PyObject = json().callAttr("loads", JSONObject(value).toString())

    class BridgeException(val code: String, override val message: String) : RuntimeException(message)

    private fun JSONObject.toFlutterMap(): Map<String, Any?> = keys().asSequence().associateWith { key -> toFlutterValue(get(key)) }
    private fun JSONArray.toFlutterList(): List<Any?> = List(length()) { index -> toFlutterValue(get(index)) }
    private fun toFlutterValue(value: Any?): Any? = when (value) {
        JSONObject.NULL -> null
        is JSONObject -> value.toFlutterMap()
        is JSONArray -> value.toFlutterList()
        else -> value
    }

    private companion object { const val TAG = "DomainGuardBridge" }
}
