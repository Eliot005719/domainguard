package com.example.domainguard

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private lateinit var bridge: PythonEngineBridge

    private var pendingVpnStartResult: MethodChannel.Result? = null
    private var pendingVpnPermissionOnlyResult: MethodChannel.Result? = null
    private var vpnEventSink: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = EngineRegistry.getBridge(applicationContext)

        // Existing Python Policy Engine MethodChannel (preserved intact).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            executor.execute {
                try {
                    val value = when (call.method) {
                        "initializeEngine" -> bridge.initialize()
                        "loadPolicySnapshot" -> {
                            val status = bridge.loadPolicySnapshot(call.requiredMap())
                            EngineRegistry.onSnapshotUpdated?.invoke()
                            status
                        }
                        "evaluateEvent" -> bridge.evaluateEvent(call.requiredMap())
                        "getEngineStatus" -> bridge.status()
                        else -> null
                    }
                    mainHandler.post {
                        if (value == null) result.notImplemented() else result.success(value)
                    }
                } catch (error: PythonEngineBridge.BridgeException) {
                    Log.w(TAG, "Policy engine request failed: ${error.code}")
                    mainHandler.post { result.error(error.code, error.message, null) }
                } catch (error: Exception) {
                    Log.e(TAG, "Unexpected policy engine failure", error)
                    mainHandler.post { result.error("ENGINE_FAILURE", "Policy engine operation failed", null) }
                }
            }
        }

        // Native VPN control MethodChannel.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VPN_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getVpnStatus" -> {
                    val permissionGranted = VpnService.prepare(this) == null
                    result.success(VpnStateRegistry.statusSnapshot(permissionGranted))
                }
                "startVpn" -> handleStartVpn(result)
                "stopVpn" -> {
                    val stopIntent = Intent(this, DomainGuardVpnService::class.java).apply {
                        action = DomainGuardVpnService.ACTION_STOP
                    }
                    startService(stopIntent)
                    val permissionGranted = VpnService.prepare(this) == null
                    result.success(VpnStateRegistry.statusSnapshot(permissionGranted))
                }
                "getRecentNativeEvents" -> {
                    result.success(VpnStateRegistry.getRecentEvents())
                }
                "clearNativeEvents" -> {
                    VpnStateRegistry.clearEvents()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // Platform integration channel: PackageManager apps, permissions, and persistent preferences.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PLATFORM_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInstalledApps" -> {
                    executor.execute {
                        try {
                            val apps = InstalledAppsProvider.listLaunchableApps(applicationContext)
                            mainHandler.post { result.success(apps) }
                        } catch (error: Exception) {
                            Log.e(TAG, "Failed to enumerate installed apps", error)
                            mainHandler.post {
                                result.error("APPS_QUERY_FAILED", error.message ?: "Unable to query installed apps", null)
                            }
                        }
                    }
                }
                "getPermissionStatus" -> {
                    result.success(PermissionsHelper.getPermissionStatus(applicationContext))
                }
                "requestVpnPermission" -> {
                    val prepareIntent = VpnService.prepare(this)
                    if (prepareIntent == null) {
                        result.success("granted")
                    } else {
                        pendingVpnPermissionOnlyResult = result
                        startActivityForResult(prepareIntent, VPN_PERMISSION_ONLY_REQUEST)
                    }
                }
                "loadUserState" -> {
                    val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    result.success(prefs.getString(PREFS_KEY_STATE, null))
                }
                "saveUserState" -> {
                    val json = call.argument<String>("json")
                    if (json == null) {
                        result.error("INVALID_ARGUMENT", "Missing json payload", null)
                    } else {
                        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                        prefs.edit().putString(PREFS_KEY_STATE, json).apply()
                        result.success(true)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // Independent native application restriction subsystem.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            APP_BLOCKING_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method == "openAccessibilitySettings") {
                try {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(true)
                } catch (error: Exception) {
                    Log.e(TAG, "Unable to open Accessibility settings", error)
                    result.success(false)
                }
                return@setMethodCallHandler
            }

            executor.execute {
                try {
                    val manager = ApplicationBlockingRuntime.manager(applicationContext)
                    val value = when (call.method) {
                        "getApplicationBlockingState" -> applicationBlockingState(manager)
                        "getApplicationBlockingServiceStatus" ->
                            ApplicationBlockingRuntime.status(applicationContext)
                        "setSelectedApps" -> {
                            manager.setSelectedPackages(call.requiredPackageNames())
                            applicationBlockingState(manager)
                        }
                        "migrateLegacySelection" -> {
                            manager.migrateLegacySelectionOnce(call.requiredPackageNames())
                            applicationBlockingState(manager)
                        }
                        "restrictSelectedApps" -> {
                            val durationMillis = call.argument<Number>("durationMillis")?.toLong()
                                ?: throw IllegalArgumentException("Missing restriction duration")
                            val applications = call.selectedApplications()
                            manager.createSelectedRestrictions(applications, durationMillis)
                            applicationBlockingState(manager)
                        }
                        "emergencyRecover" -> {
                            val id = call.argument<String>("restrictionId")
                                ?: throw IllegalArgumentException("Missing restriction ID")
                            requireNotNull(manager.emergencyRecover(id)) {
                                "Restriction is no longer active"
                            }
                            applicationBlockingState(manager)
                        }
                        else -> null
                    }
                    mainHandler.post {
                        if (value == null) result.notImplemented() else result.success(value)
                    }
                } catch (error: Exception) {
                    Log.e(TAG, "Application blocking request failed", error)
                    mainHandler.post {
                        result.error(
                            "APP_BLOCKING_FAILURE",
                            error.message ?: "Application restriction request failed",
                            null,
                        )
                    }
                }
            }
        }

        // Live VPN state & DNS event stream to Flutter.
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, VPN_EVENTS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    vpnEventSink = events
                    VpnStateRegistry.onStatusChanged = { status ->
                        mainHandler.post {
                            vpnEventSink?.success(
                                mapOf("type" to "status", "payload" to status),
                            )
                        }
                    }
                    VpnStateRegistry.onDnsEventRecorded = { event ->
                        mainHandler.post {
                            vpnEventSink?.success(
                                mapOf("type" to "dns_event", "payload" to event),
                            )
                        }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    vpnEventSink = null
                    VpnStateRegistry.onStatusChanged = null
                    VpnStateRegistry.onDnsEventRecorded = null
                }
            })
    }

    private fun handleStartVpn(result: MethodChannel.Result) {
        val prepareIntent = VpnService.prepare(this)
        if (prepareIntent != null) {
            pendingVpnStartResult = result
            VpnStateRegistry.updateState(
                VpnStateRegistry.State.PERMISSION_REQUIRED,
                running = false,
                permissionGranted = false,
            )
            startActivityForResult(prepareIntent, VPN_PERMISSION_REQUEST)
            return
        }
        launchVpnService()
        result.success(VpnStateRegistry.statusSnapshot(permissionGranted = true))
    }

    @Deprecated("Required for FlutterActivity VpnService.prepare consent flow")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == VPN_PERMISSION_REQUEST) {
            val pending = pendingVpnStartResult
            pendingVpnStartResult = null
            if (resultCode == Activity.RESULT_OK) {
                launchVpnService()
                pending?.success(VpnStateRegistry.statusSnapshot(permissionGranted = true))
            } else {
                VpnStateRegistry.updateState(
                    VpnStateRegistry.State.PERMISSION_REQUIRED,
                    running = false,
                    error = "VPN permission was denied.",
                    permissionGranted = false,
                )
                pending?.success(VpnStateRegistry.statusSnapshot(permissionGranted = false))
            }
        } else if (requestCode == VPN_PERMISSION_ONLY_REQUEST) {
            val pending = pendingVpnPermissionOnlyResult
            pendingVpnPermissionOnlyResult = null
            pending?.success(if (resultCode == Activity.RESULT_OK) "granted" else "denied")
        }
    }

    private fun launchVpnService() {
        val intent = Intent(this, DomainGuardVpnService::class.java).apply {
            action = DomainGuardVpnService.ACTION_START
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
    }

    override fun onDestroy() {
        VpnStateRegistry.onStatusChanged = null
        VpnStateRegistry.onDnsEventRecorded = null
        executor.shutdownNow()
        super.onDestroy()
    }

    private fun MethodCall.requiredMap(): Map<String, Any?> {
        @Suppress("UNCHECKED_CAST")
        return arguments as? Map<String, Any?>
            ?: throw PythonEngineBridge.BridgeException("INVALID_ARGUMENT", "Request must be an object")
    }

    private fun MethodCall.requiredPackageNames(): Set<String> {
        val values = argument<List<*>>("packageNames")
            ?: throw IllegalArgumentException("Missing selected package names")
        return values.map { it as? String ?: throw IllegalArgumentException("Invalid package name") }
            .toSet()
    }

    private fun MethodCall.selectedApplications(): List<ApplicationSelection> {
        val values = argument<List<*>>("applications")
            ?: throw IllegalArgumentException("Missing selected applications")
        val packageManager = applicationContext.packageManager
        return values.map { value ->
            val item = value as? Map<*, *>
                ?: throw IllegalArgumentException("Application selection must be an object")
            val packageName = item["packageName"] as? String
                ?: throw IllegalArgumentException("Application package name is missing")
            if (packageName == applicationContext.packageName) {
                throw IllegalArgumentException("DomainGuard cannot be restricted")
            }
            val appInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getApplicationInfo(
                    packageName,
                    android.content.pm.PackageManager.ApplicationInfoFlags.of(0L),
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getApplicationInfo(packageName, 0)
            }
            ApplicationSelection(
                packageName = packageName,
                appName = packageManager.getApplicationLabel(appInfo).toString(),
            )
        }
    }

    private fun applicationBlockingState(
        manager: ApplicationRestrictionManager,
    ): Map<String, Any?> {
        val restrictions = manager.restrictions()
        return mapOf(
            "accessibilityEnabled" to
                ApplicationBlockingRuntime.isAccessibilityServiceEnabled(applicationContext),
            "serviceConnected" to ApplicationBlockingRuntime.accessibilityServiceConnected,
            "selectedPackages" to manager.selectedPackages().toList(),
            "restrictions" to restrictions.map { restriction ->
                mapOf(
                    "id" to restriction.id,
                    "packageName" to restriction.packageName,
                    "appName" to restriction.appName,
                    "startedAtEpochMillis" to restriction.startedAtEpochMillis,
                    "expiresAtEpochMillis" to restriction.expiresAtEpochMillis,
                    "status" to restriction.status.name,
                    "recoveredAtEpochMillis" to restriction.recoveredAtEpochMillis,
                )
            },
        )
    }

    private companion object {
        const val CHANNEL = "com.example.domainguard/policy_engine"
        const val VPN_CHANNEL = "com.example.domainguard/vpn_control"
        const val VPN_EVENTS_CHANNEL = "com.example.domainguard/vpn_events"
        const val PLATFORM_CHANNEL = "com.example.domainguard/platform"
        const val APP_BLOCKING_CHANNEL = "com.example.domainguard/app_blocking"
        const val VPN_PERMISSION_REQUEST = 9001
        const val VPN_PERMISSION_ONLY_REQUEST = 9002
        const val PREFS_NAME = "domainguard_state"
        const val PREFS_KEY_STATE = "user_state_v1"
        const val TAG = "DomainGuardBridge"
    }
}
