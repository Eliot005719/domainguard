package com.example.domainguard

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import android.util.Log
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.time.Instant
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Local DNS-filtering VpnService.
 *
 * Captures IPv4/IPv6 DNS queries via a local TUN interface, evaluates queried
 * domains through the embedded Python policy engine ([PythonEngineBridge]),
 * returns NXDOMAIN for blocked domains, and forwards allowed queries to
 * upstream DNS resolvers over protected sockets.
 */
class DomainGuardVpnService : VpnService() {
    private val running = AtomicBoolean(false)
    private var tunInterface: ParcelFileDescriptor? = null
    private var tunOutput: FileOutputStream? = null
    private val writeLock = Any()
    private var readerThread: Thread? = null
    private var workerPool: ExecutorService? = null

    private data class CachedDecision(
        val decision: String,
        val reason: String,
        val cachedAtMs: Long,
    )

    private val decisionCache = ConcurrentHashMap<String, CachedDecision>()

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        EngineRegistry.onSnapshotUpdated = {
            decisionCache.clear()
            Log.i(TAG, "Cleared DNS decision cache after policy snapshot update")
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopVpn(VpnStateRegistry.State.STOPPED, null)
                return START_NOT_STICKY
            }
            ACTION_START, null -> {
                if (!running.get()) {
                    startVpn()
                }
                return START_STICKY
            }
            else -> return START_NOT_STICKY
        }
    }

    override fun onRevoke() {
        Log.w(TAG, "VPN permission revoked by system or user")
        stopVpn(
            VpnStateRegistry.State.PERMISSION_REQUIRED,
            "VPN permission was revoked.",
            permissionGranted = false,
        )
        super.onRevoke()
    }

    override fun onDestroy() {
        EngineRegistry.onSnapshotUpdated = null
        if (running.get()) {
            stopVpn(VpnStateRegistry.State.STOPPED, null)
        }
        super.onDestroy()
    }

    private fun startVpn() {
        VpnStateRegistry.updateState(VpnStateRegistry.State.STARTING, running = false)

        try {
            val bridge = EngineRegistry.getBridge(applicationContext)
            val status = bridge.status()
            if (status["snapshotLoaded"] != true) {
                stopVpn(
                    VpnStateRegistry.State.ERROR,
                    "Policy snapshot is not loaded in the Python engine.",
                )
                return
            }

            val notification = buildNotification("DNS filtering active")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }

            val builder = Builder()
                .setSession("DomainGuard DNS")
                .setMtu(1500)
                .addAddress("10.88.0.2", 32)
                .addDnsServer("10.88.0.1")
                .addRoute("10.88.0.1", 32)
                .addAddress("fd00:88::2", 128)
                .addDnsServer("fd00:88::1")
                .addRoute("fd00:88::1", 128)
                .setBlocking(true)

            try {
                builder.addDisallowedApplication(packageName)
            } catch (e: Exception) {
                Log.w(TAG, "Could not exclude self from VPN: ${e.message}")
            }

            val pfd = builder.establish()
            if (pfd == null) {
                stopVpn(
                    VpnStateRegistry.State.PERMISSION_REQUIRED,
                    "Unable to establish VPN interface. Grant VPN permission.",
                    permissionGranted = false,
                )
                return
            }

            tunInterface = pfd
            tunOutput = FileOutputStream(pfd.fileDescriptor)
            workerPool = Executors.newFixedThreadPool(4)
            running.set(true)

            readerThread = Thread({ runPacketLoop(pfd) }, "DomainGuardVpnReader").apply {
                start()
            }

            VpnStateRegistry.updateState(
                VpnStateRegistry.State.PROTECTED,
                running = true,
                permissionGranted = true,
            )
            Log.i(TAG, "DomainGuard VPN started successfully")
        } catch (error: Exception) {
            Log.e(TAG, "Failed to start DomainGuard VPN", error)
            stopVpn(
                VpnStateRegistry.State.ERROR,
                error.message ?: "Failed to start VPN service",
            )
        }
    }

    private fun runPacketLoop(pfd: ParcelFileDescriptor) {
        val input = FileInputStream(pfd.fileDescriptor)
        val buffer = ByteArray(32767)

        while (running.get()) {
            try {
                val length = input.read(buffer)
                if (length <= 0) {
                    if (length < 0) break
                    continue
                }
                val parsed = DnsPacketProcessor.parse(buffer, length) ?: continue
                workerPool?.execute {
                    handleDnsRequest(parsed)
                }
            } catch (error: Exception) {
                if (running.get()) {
                    Log.e(TAG, "TUN packet loop error", error)
                    stopVpn(
                        VpnStateRegistry.State.ERROR,
                        "VPN packet loop interrupted: ${error.message}",
                    )
                }
                break
            }
        }
    }

    private fun handleDnsRequest(request: DnsPacketProcessor.ParsedDnsPacket) {
        if (!running.get()) return
        val domain = request.domain
        val (decision, reason) = evaluateDomain(domain)

        val isBlock = decision.equals("BLOCK", ignoreCase = true)
        if (isBlock) {
            VpnStateRegistry.blockedCount.incrementAndGet()
            val nx = DnsPacketProcessor.buildNxDomainDnsPayload(request.dnsPayload)
            if (nx != null) {
                writeTunPacket(DnsPacketProcessor.wrapResponsePacket(request, nx))
            }
        } else {
            VpnStateRegistry.allowedCount.incrementAndGet()
            val upstream = forwardDnsQuery(request.dnsPayload)
            if (upstream != null) {
                writeTunPacket(DnsPacketProcessor.wrapResponsePacket(request, upstream))
            }
        }

        VpnStateRegistry.recordDnsEvent(
            mapOf(
                "id" to "vpn_${System.nanoTime()}",
                "timestamp" to Instant.now().toString(),
                "eventType" to "DNS_QUERY",
                "subject" to domain,
                "decision" to if (isBlock) "BLOCK" else "ALLOW",
                "reason" to reason,
                "sourceApp" to null,
                "isRecorded" to true,
            ),
        )
    }

    private fun evaluateDomain(domain: String): Pair<String, String> {
        val now = System.currentTimeMillis()
        val cached = decisionCache[domain]
        if (cached != null && (now - cached.cachedAtMs) < DECISION_CACHE_TTL_MS) {
            return cached.decision to cached.reason
        }

        return try {
            val bridge = EngineRegistry.getBridge(applicationContext)
            val result = bridge.evaluateEvent(
                mapOf(
                    "event_type" to "DNS_QUERY",
                    "subject" to domain,
                    "occurred_at" to Instant.now().toString(),
                ),
            )
            val decision = (result["decision"] as? String) ?: "ALLOW"
            val reason = (result["reason"] as? String) ?: "Evaluated by Python engine"
            decisionCache[domain] = CachedDecision(decision, reason, now)
            decision to reason
        } catch (error: Exception) {
            Log.w(TAG, "Python evaluation failed for $domain: ${error.message}")
            "ALLOW" to "Fallback allow (engine error)"
        }
    }

    private fun forwardDnsQuery(dnsPayload: ByteArray): ByteArray? {
        for (resolver in UPSTREAM_RESOLVERS) {
            var socket: DatagramSocket? = null
            try {
                socket = DatagramSocket()
                if (!protect(socket)) {
                    Log.w(TAG, "Socket protect() failed for $resolver")
                    continue
                }
                socket.soTimeout = UPSTREAM_TIMEOUT_MS
                val address = InetAddress.getByName(resolver)
                val outPacket = DatagramPacket(dnsPayload, dnsPayload.size, address, 53)
                socket.send(outPacket)

                val respBuf = ByteArray(4096)
                val inPacket = DatagramPacket(respBuf, respBuf.size)
                socket.receive(inPacket)
                return respBuf.copyOf(inPacket.length)
            } catch (error: Exception) {
                Log.d(TAG, "Upstream DNS $resolver failed: ${error.message}")
            } finally {
                socket?.close()
            }
        }
        return null
    }

    private fun writeTunPacket(packet: ByteArray) {
        if (!running.get()) return
        synchronized(writeLock) {
            try {
                tunOutput?.write(packet)
            } catch (error: Exception) {
                if (running.get()) {
                    Log.w(TAG, "Failed writing response to TUN: ${error.message}")
                }
            }
        }
    }

    private fun stopVpn(
        targetState: VpnStateRegistry.State,
        errorMessage: String?,
        permissionGranted: Boolean = prepare(this) == null,
    ) {
        running.set(false)
        decisionCache.clear()

        try {
            tunInterface?.close()
        } catch (_: Exception) {
        }
        tunInterface = null
        tunOutput = null

        workerPool?.shutdownNow()
        workerPool = null

        readerThread?.interrupt()
        readerThread = null

        @Suppress("DEPRECATION")
        stopForeground(true)
        stopSelf()

        VpnStateRegistry.updateState(
            state = targetState,
            running = false,
            error = errorMessage,
            permissionGranted = permissionGranted,
        )
        Log.i(TAG, "DomainGuard VPN stopped ($targetState)")
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            val channel = NotificationChannel(
                CHANNEL_ID,
                "DomainGuard Protection",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Active local DNS filtering status"
                setShowBadge(false)
            }
            manager?.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(contentText: String): Notification {
        val launchIntent = Intent(this, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setContentTitle("DomainGuard")
            .setContentText(contentText)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .build()
    }

    companion object {
        const val ACTION_START = "com.example.domainguard.VPN_START"
        const val ACTION_STOP = "com.example.domainguard.VPN_STOP"
        private const val CHANNEL_ID = "domainguard_vpn"
        private const val NOTIFICATION_ID = 1001
        private const val DECISION_CACHE_TTL_MS = 5_000L
        private const val UPSTREAM_TIMEOUT_MS = 2_500
        private val UPSTREAM_RESOLVERS = listOf("1.1.1.1", "8.8.8.8")
        private const val TAG = "DomainGuardVpn"
    }
}
