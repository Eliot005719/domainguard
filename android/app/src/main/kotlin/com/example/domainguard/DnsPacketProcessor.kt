package com.example.domainguard

import java.nio.ByteBuffer
import java.util.Locale

/**
 * Safe, bounds-checked IPv4/IPv6 UDP/DNS packet parser and response builder.
 */
object DnsPacketProcessor {
    private const val PROTO_UDP = 17
    private const val DNS_PORT = 53
    private const val MAX_LABEL_JUMPS = 12

    data class ParsedDnsPacket(
        val isIpv6: Boolean,
        val srcIp: ByteArray,
        val dstIp: ByteArray,
        val srcPort: Int,
        val dstPort: Int,
        val dnsPayload: ByteArray,
        val domain: String,
    )

    fun parse(packet: ByteArray, length: Int): ParsedDnsPacket? {
        if (length < 28) return null
        val version = (packet[0].toInt() ushr 4) and 0x0F
        return when (version) {
            4 -> parseIpv4(packet, length)
            6 -> parseIpv6(packet, length)
            else -> null
        }
    }

    private fun parseIpv4(packet: ByteArray, length: Int): ParsedDnsPacket? {
        val ihl = (packet[0].toInt() and 0x0F) * 4
        if (ihl < 20 || length < ihl + 8) return null
        val protocol = packet[9].toInt() and 0xFF
        if (protocol != PROTO_UDP) return null

        val totalLen = ((packet[2].toInt() and 0xFF) shl 8) or (packet[3].toInt() and 0xFF)
        val effectiveLen = minOf(length, totalLen)
        if (effectiveLen < ihl + 8) return null

        val srcIp = packet.copyOfRange(12, 16)
        val dstIp = packet.copyOfRange(16, 20)
        return parseUdpAndDns(
            isIpv6 = false,
            srcIp = srcIp,
            dstIp = dstIp,
            packet = packet,
            udpOffset = ihl,
            packetLength = effectiveLen,
        )
    }

    private fun parseIpv6(packet: ByteArray, length: Int): ParsedDnsPacket? {
        if (length < 48) return null
        val nextHeader = packet[6].toInt() and 0xFF
        if (nextHeader != PROTO_UDP) return null

        val payloadLen = ((packet[4].toInt() and 0xFF) shl 8) or (packet[5].toInt() and 0xFF)
        val effectiveLen = minOf(length, 40 + payloadLen)
        if (effectiveLen < 48) return null

        val srcIp = packet.copyOfRange(8, 24)
        val dstIp = packet.copyOfRange(24, 40)
        return parseUdpAndDns(
            isIpv6 = true,
            srcIp = srcIp,
            dstIp = dstIp,
            packet = packet,
            udpOffset = 40,
            packetLength = effectiveLen,
        )
    }

    private fun parseUdpAndDns(
        isIpv6: Boolean,
        srcIp: ByteArray,
        dstIp: ByteArray,
        packet: ByteArray,
        udpOffset: Int,
        packetLength: Int,
    ): ParsedDnsPacket? {
        val srcPort = ((packet[udpOffset].toInt() and 0xFF) shl 8) or
            (packet[udpOffset + 1].toInt() and 0xFF)
        val dstPort = ((packet[udpOffset + 2].toInt() and 0xFF) shl 8) or
            (packet[udpOffset + 3].toInt() and 0xFF)
        if (dstPort != DNS_PORT) return null

        val udpLen = ((packet[udpOffset + 4].toInt() and 0xFF) shl 8) or
            (packet[udpOffset + 5].toInt() and 0xFF)
        val dnsOffset = udpOffset + 8
        val dnsLen = minOf(udpLen - 8, packetLength - dnsOffset)
        if (dnsLen < 12) return null

        val dnsPayload = packet.copyOfRange(dnsOffset, dnsOffset + dnsLen)
        val domain = extractQueryDomain(dnsPayload) ?: return null

        return ParsedDnsPacket(
            isIpv6 = isIpv6,
            srcIp = srcIp,
            dstIp = dstIp,
            srcPort = srcPort,
            dstPort = dstPort,
            dnsPayload = dnsPayload,
            domain = domain,
        )
    }

    /**
     * Extracts and normalizes the first QNAME from a DNS query payload.
     */
    fun extractQueryDomain(dns: ByteArray): String? {
        if (dns.size < 13) return null
        // QR bit (bit 7 of byte 2) must be 0 for a query.
        if ((dns[2].toInt() and 0x80) != 0) return null
        val qdCount = ((dns[4].toInt() and 0xFF) shl 8) or (dns[5].toInt() and 0xFF)
        if (qdCount < 1) return null

        val labels = mutableListOf<String>()
        var idx = 12
        var jumps = 0

        while (idx < dns.size) {
            val len = dns[idx].toInt() and 0xFF
            if (len == 0) break
            // Compression pointer (top two bits = 11)
            if ((len and 0xC0) == 0xC0) {
                if (idx + 1 >= dns.size || jumps >= MAX_LABEL_JUMPS) return null
                val ptr = ((len and 0x3F) shl 8) or (dns[idx + 1].toInt() and 0xFF)
                if (ptr >= dns.size) return null
                idx = ptr
                jumps++
                continue
            }
            if ((len and 0xC0) != 0) return null
            idx++
            if (idx + len > dns.size) return null
            val label = String(dns, idx, len, Charsets.US_ASCII)
            labels.add(label)
            idx += len
        }

        if (labels.isEmpty()) return null
        return labels.joinToString(".")
            .trim()
            .trimEnd('.')
            .lowercase(Locale.ROOT)
            .takeIf { it.isNotEmpty() }
    }

    /**
     * Builds a valid DNS NXDOMAIN (RCODE = 3) response from the original DNS query.
     */
    fun buildNxDomainDnsPayload(query: ByteArray): ByteArray? {
        if (query.size < 12) return null
        val out = query.copyOf()
        // Set QR = 1, keep OPCODE, copy RD, set RA = 1, RCODE = 3 (NXDOMAIN).
        val rd = query[2].toInt() and 0x01
        out[2] = (0x80 or rd).toByte()
        out[3] = 0x83.toByte()
        // Zero ANCOUNT, NSCOUNT, ARCOUNT so question section remains intact.
        out[6] = 0; out[7] = 0
        out[8] = 0; out[9] = 0
        out[10] = 0; out[11] = 0
        return out
    }

    /**
     * Wraps a DNS response payload into a valid IPv4/UDP or IPv6/UDP packet
     * addressed back to the requesting application.
     */
    fun wrapResponsePacket(request: ParsedDnsPacket, dnsResponse: ByteArray): ByteArray {
        return if (request.isIpv6) {
            wrapIpv6Udp(
                srcIp = request.dstIp,
                dstIp = request.srcIp,
                srcPort = request.dstPort,
                dstPort = request.srcPort,
                payload = dnsResponse,
            )
        } else {
            wrapIpv4Udp(
                srcIp = request.dstIp,
                dstIp = request.srcIp,
                srcPort = request.dstPort,
                dstPort = request.srcPort,
                payload = dnsResponse,
            )
        }
    }

    private fun wrapIpv4Udp(
        srcIp: ByteArray,
        dstIp: ByteArray,
        srcPort: Int,
        dstPort: Int,
        payload: ByteArray,
    ): ByteArray {
        val udpLen = 8 + payload.size
        val totalLen = 20 + udpLen
        val buf = ByteBuffer.allocate(totalLen)

        // IPv4 header
        buf.put(0x45.toByte()) // Version 4, IHL 5
        buf.put(0x00.toByte()) // DSCP/ECN
        buf.putShort(totalLen.toShort())
        buf.putShort(0) // Identification
        buf.putShort(0x4000.toShort()) // Don't Fragment
        buf.put(64.toByte()) // TTL
        buf.put(PROTO_UDP.toByte())
        buf.putShort(0) // Checksum placeholder
        buf.put(srcIp)
        buf.put(dstIp)

        // UDP header
        buf.putShort(srcPort.toShort())
        buf.putShort(dstPort.toShort())
        buf.putShort(udpLen.toShort())
        buf.putShort(0) // UDP checksum placeholder
        buf.put(payload)

        val bytes = buf.array()
        val ipChecksum = computeChecksum(bytes, 0, 20)
        bytes[10] = (ipChecksum ushr 8).toByte()
        bytes[11] = (ipChecksum and 0xFF).toByte()

        val udpChecksum = computeIpv4UdpChecksum(srcIp, dstIp, bytes, 20, udpLen)
        bytes[26] = (udpChecksum ushr 8).toByte()
        bytes[27] = (udpChecksum and 0xFF).toByte()
        return bytes
    }

    private fun wrapIpv6Udp(
        srcIp: ByteArray,
        dstIp: ByteArray,
        srcPort: Int,
        dstPort: Int,
        payload: ByteArray,
    ): ByteArray {
        val udpLen = 8 + payload.size
        val totalLen = 40 + udpLen
        val buf = ByteBuffer.allocate(totalLen)

        // IPv6 header
        buf.putInt(0x60000000) // Version 6
        buf.putShort(udpLen.toShort())
        buf.put(PROTO_UDP.toByte())
        buf.put(64.toByte()) // Hop limit
        buf.put(srcIp)
        buf.put(dstIp)

        // UDP header
        buf.putShort(srcPort.toShort())
        buf.putShort(dstPort.toShort())
        buf.putShort(udpLen.toShort())
        buf.putShort(0) // UDP checksum placeholder
        buf.put(payload)

        val bytes = buf.array()
        val udpChecksum = computeIpv6UdpChecksum(srcIp, dstIp, bytes, 40, udpLen)
        bytes[46] = (udpChecksum ushr 8).toByte()
        bytes[47] = (udpChecksum and 0xFF).toByte()
        return bytes
    }

    private fun computeChecksum(data: ByteArray, offset: Int, length: Int): Int {
        var sum = 0L
        var i = offset
        val end = offset + length
        while (i + 1 < end) {
            sum += ((data[i].toInt() and 0xFF) shl 8) or (data[i + 1].toInt() and 0xFF)
            i += 2
        }
        if (i < end) {
            sum += (data[i].toInt() and 0xFF) shl 8
        }
        while ((sum ushr 16) != 0L) {
            sum = (sum and 0xFFFF) + (sum ushr 16)
        }
        return (sum.inv() and 0xFFFF).toInt()
    }

    private fun computeIpv4UdpChecksum(
        srcIp: ByteArray,
        dstIp: ByteArray,
        packet: ByteArray,
        udpOffset: Int,
        udpLen: Int,
    ): Int {
        var sum = 0L
        sum += ((srcIp[0].toInt() and 0xFF) shl 8) or (srcIp[1].toInt() and 0xFF)
        sum += ((srcIp[2].toInt() and 0xFF) shl 8) or (srcIp[3].toInt() and 0xFF)
        sum += ((dstIp[0].toInt() and 0xFF) shl 8) or (dstIp[1].toInt() and 0xFF)
        sum += ((dstIp[2].toInt() and 0xFF) shl 8) or (dstIp[3].toInt() and 0xFF)
        sum += PROTO_UDP.toLong()
        sum += udpLen.toLong()

        var i = udpOffset
        val end = udpOffset + udpLen
        while (i + 1 < end) {
            sum += ((packet[i].toInt() and 0xFF) shl 8) or (packet[i + 1].toInt() and 0xFF)
            i += 2
        }
        if (i < end) {
            sum += (packet[i].toInt() and 0xFF) shl 8
        }
        while ((sum ushr 16) != 0L) {
            sum = (sum and 0xFFFF) + (sum ushr 16)
        }
        val res = (sum.inv() and 0xFFFF).toInt()
        return if (res == 0) 0xFFFF else res
    }

    private fun computeIpv6UdpChecksum(
        srcIp: ByteArray,
        dstIp: ByteArray,
        packet: ByteArray,
        udpOffset: Int,
        udpLen: Int,
    ): Int {
        var sum = 0L
        for (i in 0 until 16 step 2) {
            sum += ((srcIp[i].toInt() and 0xFF) shl 8) or (srcIp[i + 1].toInt() and 0xFF)
            sum += ((dstIp[i].toInt() and 0xFF) shl 8) or (dstIp[i + 1].toInt() and 0xFF)
        }
        sum += udpLen.toLong()
        sum += PROTO_UDP.toLong()

        var i = udpOffset
        val end = udpOffset + udpLen
        while (i + 1 < end) {
            sum += ((packet[i].toInt() and 0xFF) shl 8) or (packet[i + 1].toInt() and 0xFF)
            i += 2
        }
        if (i < end) {
            sum += (packet[i].toInt() and 0xFF) shl 8
        }
        while ((sum ushr 16) != 0L) {
            sum = (sum and 0xFFFF) + (sum ushr 16)
        }
        val res = (sum.inv() and 0xFFFF).toInt()
        return if (res == 0) 0xFFFF else res
    }
}
