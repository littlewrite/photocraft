package dev.photocraft.mobile.camera

import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import java.io.IOException

internal fun le16(bytes: ByteArray, offset: Int): Int =
    (bytes[offset].toInt() and 0xff) or ((bytes[offset + 1].toInt() and 0xff) shl 8)

internal fun le32(bytes: ByteArray, offset: Int): Int =
    (bytes[offset].toInt() and 0xff) or
        ((bytes[offset + 1].toInt() and 0xff) shl 8) or
        ((bytes[offset + 2].toInt() and 0xff) shl 16) or
        ((bytes[offset + 3].toInt() and 0xff) shl 24)

internal fun put16(bytes: ByteArray, offset: Int, value: Int) {
    bytes[offset] = value.toByte()
    bytes[offset + 1] = (value ushr 8).toByte()
}

internal fun put32(bytes: ByteArray, offset: Int, value: Int) {
    bytes[offset] = value.toByte()
    bytes[offset + 1] = (value ushr 8).toByte()
    bytes[offset + 2] = (value ushr 16).toByte()
    bytes[offset + 3] = (value ushr 24).toByte()
}

internal fun hex(bytes: ByteArray, limit: Int = 24): String =
    bytes.take(limit).joinToString("") { String.format("%02X", it) }

/** The response container's code, parameters and the data phase that preceded it. */
class PtpResult(val code: Int, val params: IntArray, val data: ByteArray) {
    val isOkay: Boolean get() = code == 0x2001
    val status: String get() = String.format("0x%04x", code)
}

/**
 * PTP over USB on Android's USB host API: one bulk pair, 12-byte containers, one
 * transaction in flight. The framing matches Compositor's `SonyUSBTransport.mm`;
 * only the host calls differ.
 */
class PtpUsbLink private constructor(
    val device: UsbDevice,
    private val connection: UsbDeviceConnection,
    private val iface: UsbInterface,
    private val endpointIn: UsbEndpoint,
    private val endpointOut: UsbEndpoint,
    private val endpointInterrupt: UsbEndpoint?,
    private val log: (String) -> Unit,
) {
    private var transactionID = 0

    val interfaceNumber: Int get() = iface.id
    val bulkInPacketSize: Int get() = endpointIn.maxPacketSize

    /** One queued Sony event container, or null when the interrupt pipe has nothing ready. */
    fun readEvent(timeoutMillis: Int = 200): ByteArray? {
        val endpoint = endpointInterrupt ?: return null
        val buffer = ByteArray(maxOf(512, endpoint.maxPacketSize))
        val read = connection.bulkTransfer(endpoint, buffer, 0, buffer.size, timeoutMillis)
        if (read < HEADER) return null
        return buffer.copyOfRange(0, read)
    }

    fun close() {
        runCatching { connection.releaseInterface(iface) }.onFailure { log("releaseInterface: ${it.message}") }
        connection.close()
    }

    /**
     * Sends one PTP operation and returns its response with the data phase.
     * [outData] is the value-only payload; the data container is built here.
     */
    fun transact(command: ByteArray, outData: ByteArray? = null, timeoutMillis: Int = 8_000): PtpResult {
        require(command.size >= HEADER) { "command shorter than a PTP header" }
        transactionID += 1
        if (transactionID >= 0xFFFFFFFE) transactionID = 1
        val packet = command.copyOf()
        put32(packet, 8, transactionID)
        write(packet, timeoutMillis)
        if (outData != null && outData.isNotEmpty()) {
            write(container(DATA, le16(packet, 6), transactionID, outData), timeoutMillis)
        }
        var data = ByteArray(0)
        repeat(4) {
            val received = readContainer(timeoutMillis)
            when (le16(received, 4)) {
                DATA -> data += received.copyOfRange(HEADER, received.size)
                RESPONSE -> {
                    val returned = le32(received, 8)
                    if (returned != transactionID) {
                        log("PTP transaction $returned arrived while waiting for $transactionID")
                    }
                    val count = (received.size - HEADER) / 4
                    return PtpResult(
                        le16(received, 6),
                        IntArray(count) { le32(received, HEADER + it * 4) },
                        data,
                    )
                }
                else -> throw IOException("unexpected PTP container type ${le16(received, 4)}")
            }
        }
        throw IOException("the body sent no PTP response")
    }

    private fun container(type: Int, code: Int, transaction: Int, payload: ByteArray): ByteArray {
        val bytes = ByteArray(HEADER + payload.size)
        put32(bytes, 0, bytes.size)
        put16(bytes, 4, type)
        put16(bytes, 6, code)
        put32(bytes, 8, transaction)
        System.arraycopy(payload, 0, bytes, HEADER, payload.size)
        return bytes
    }

    // A bulk read returns whole packets, so the first read takes a full packet and the
    // header's length says what is still on the pipe (P-070 in the spike notes).
    private fun readContainer(timeoutMillis: Int): ByteArray {
        val first = ByteArray(maxOf(512, endpointIn.maxPacketSize))
        var got = connection.bulkTransfer(endpointIn, first, 0, first.size, timeoutMillis)
        if (got < 0) {
            // A stalled endpoint answers -1 until the host clears the halt; Android has no
            // clearHalt call, so issue the standard CLEAR_FEATURE control request.
            log("bulk read stalled; clearing the endpoint halt")
            clearHalt(endpointIn)
            got = connection.bulkTransfer(endpointIn, first, 0, first.size, timeoutMillis)
        }
        if (got < HEADER) throw IOException("bulk read returned $got bytes")
        val length = le32(first, 0)
        if (length < HEADER || length > MAX_CONTAINER) throw IOException("bad PTP container length $length")
        val bytes = ByteArray(length)
        val copied = minOf(got, length)
        System.arraycopy(first, 0, bytes, 0, copied)
        if (copied < length) {
            if (length > MAX_BULK_TRANSFER) {
                log("reading $length bytes in ${(length + MAX_BULK_TRANSFER - 1) / MAX_BULK_TRANSFER} chunks")
            }
            readFully(bytes, copied, length - copied, timeoutMillis)
        }
        return bytes
    }

    /**
     * usbfs refuses one bulk URB larger than 16 KB (`MAX_USBFS_BUFFER_SIZE`), and Android
     * reports that refusal as -1 on the very first read past the boundary. A live-view
     * frame is about 110 KB, so the remainder of a data container is read in windows.
     */
    private fun readFully(buffer: ByteArray, from: Int, length: Int, timeoutMillis: Int) {
        var offset = from
        val end = from + length
        var cleared = false
        while (offset < end) {
            val chunk = minOf(end - offset, MAX_BULK_TRANSFER)
            var read = connection.bulkTransfer(endpointIn, buffer, offset, chunk, timeoutMillis)
            if (read < 0 && !cleared) {
                log("bulk read stalled at $offset of $end; clearing the endpoint halt")
                clearHalt(endpointIn)
                cleared = true
                read = connection.bulkTransfer(endpointIn, buffer, offset, chunk, timeoutMillis)
            }
            if (read <= 0) throw IOException("bulk read failed ($read) at $offset of $end")
            offset += read
        }
    }

    private fun write(bytes: ByteArray, timeoutMillis: Int) {
        var offset = 0
        var cleared = false
        while (offset < bytes.size) {
            val chunk = minOf(bytes.size - offset, MAX_BULK_TRANSFER)
            var written = connection.bulkTransfer(endpointOut, bytes, offset, chunk, timeoutMillis)
            if (written < 0 && !cleared) {
                log("bulk write stalled; clearing the endpoint halt")
                clearHalt(endpointOut)
                cleared = true
                written = connection.bulkTransfer(endpointOut, bytes, offset, chunk, timeoutMillis)
            }
            if (written <= 0) throw IOException("bulk write failed ($written) at $offset of ${bytes.size}")
            offset += written
        }
    }

    /**
     * Discards packets the body left on the pipe after a refused operation. A failed
     * GetObject can ship a placeholder data container; leaving it there stalls the next
     * transaction.
     */
    fun drainInput(maxPackets: Int = 4) {
        val buffer = ByteArray(maxOf(512, endpointIn.maxPacketSize))
        repeat(maxPackets) {
            val read = connection.bulkTransfer(endpointIn, buffer, 0, buffer.size, 120)
            if (read <= 0) return
            log("drained $read stray bytes from the event pipe")
        }
    }

    /** USB standard CLEAR_FEATURE(ENDPOINT_HALT): bmRequestType 0x02, bRequest 0x01. */
    private fun clearHalt(endpoint: UsbEndpoint) {
        val result = connection.controlTransfer(0x02, 0x01, 0x0000, endpoint.address, null, 0, 1_000)
        log("clear halt 0x${endpoint.address.toString(16)} -> $result")
    }

    companion object {
        const val VENDOR_SONY = 0x054C
        private const val HEADER = 12
        private const val DATA = 2
        private const val RESPONSE = 3
        /** A 24-megapixel ARW arrives in one 25 MB container; the old 16 MB cap rejected it. */
        private const val MAX_CONTAINER = 64 * 1024 * 1024
        private const val MAX_BULK_TRANSFER = 16 * 1024

        fun find(manager: UsbManager, vendorID: Int = VENDOR_SONY): UsbDevice? =
            manager.deviceList.values.firstOrNull { it.vendorId == vendorID }

        /** Opens the interface that carries the PTP bulk pair; class 6/1 wins over any other pair. */
        fun open(manager: UsbManager, device: UsbDevice, log: (String) -> Unit): PtpUsbLink {
            var best: UsbInterface? = null
            var bestScore = -1
            var bestIn: UsbEndpoint? = null
            var bestOut: UsbEndpoint? = null
            var bestInterrupt: UsbEndpoint? = null
            for (index in 0 until device.interfaceCount) {
                val candidate = device.getInterface(index)
                var score = 0
                if (candidate.interfaceClass == UsbConstants.USB_CLASS_STILL_IMAGE &&
                    candidate.interfaceSubclass == 1
                ) score += 4
                var endpointIn: UsbEndpoint? = null
                var endpointOut: UsbEndpoint? = null
                var endpointInterrupt: UsbEndpoint? = null
                for (endpointIndex in 0 until candidate.endpointCount) {
                    val endpoint = candidate.getEndpoint(endpointIndex)
                    if (endpoint.type == UsbConstants.USB_ENDPOINT_XFER_INT &&
                        endpoint.direction == UsbConstants.USB_DIR_IN
                    ) {
                        endpointInterrupt = endpoint
                        continue
                    }
                    if (endpoint.type != UsbConstants.USB_ENDPOINT_XFER_BULK) continue
                    if (endpoint.direction == UsbConstants.USB_DIR_IN) endpointIn = endpoint
                    else endpointOut = endpoint
                }
                log(
                    "interface ${candidate.id} alt ${candidate.alternateSetting} " +
                        "class 0x${candidate.interfaceClass.toString(16)} endpoints ${candidate.endpointCount}" +
                        (if (endpointIn != null && endpointOut != null) " bulk-pair" else "")
                )
                if (endpointIn == null || endpointOut == null) continue
                if (score > bestScore) {
                    best = candidate
                    bestScore = score
                    bestIn = endpointIn
                    bestOut = endpointOut
                    bestInterrupt = endpointInterrupt
                }
            }
            val iface = best ?: throw IOException("no interface with a bulk pair")
            val endpointIn = bestIn!!
            val endpointOut = bestOut!!
            val interrupt = bestInterrupt
            val connection = manager.openDevice(device) ?: throw IOException("openDevice returned null")
            if (!connection.claimInterface(iface, true)) {
                connection.close()
                throw IOException("claimInterface ${iface.id} failed")
            }
            log("claimed interface ${iface.id}, bulk in 0x${endpointIn.address.toString(16)} " +
                "(${endpointIn.maxPacketSize} bytes), out 0x${endpointOut.address.toString(16)}")
            return PtpUsbLink(device, connection, iface, endpointIn, endpointOut, interrupt, log)
        }
    }
}
