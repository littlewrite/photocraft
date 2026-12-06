package dev.photocraft.mobile.camera

/**
 * PTP and Sony camera codes the spike needs. The values and the packet layouts
 * match Compositor's `SonyRemoteControl.swift` and the macOS ImageCaptureCore probe.
 */
object SonyPtp {
    const val OPEN_SESSION = 0x1002
    const val CLOSE_SESSION = 0x1003
    const val GET_DEVICE_INFO = 0x1001
    const val GET_STORAGE_IDS = 0x1004
    const val GET_OBJECT_HANDLES = 0x1007
    const val GET_OBJECT_INFO = 0x1008
    const val GET_OBJECT = 0x1009
    /** `GetDevicePropdesc`, not a live-view operation: the ZV-E10 does not advertise it. */
    const val GET_DEVICE_PROPDESC = 0x9203
    const val INITIATE_CAPTURE = 0x100E
    const val SDIO_CONNECT = 0x9201
    const val EXTENDED_DEVICE_INFO = 0x9202
    const val SET_DEVICE_PROP_VALUE = 0x9205
    const val GET_ALL_DEVICE_PROPERTY_INFO = 0x9209
    const val CONTROL_DEVICE = 0x9207
    const val SET_CONTENTS_TRANSFER_MODE = 0x9212

    const val PROP_LIVE_VIEW_QUALITY = 0xD26A
    const val PROP_SDIO_MEDIA_PROFILE = 0xD222
    const val PROP_STILL_FILE_FORMAT = 0xD269
    const val PROP_LAST_CAPTURED_HANDLE = 0xD215
    const val PROP_FOCUS_FOUND = 0xD213

    /** `0x9207 ControlDevice` buttons: the code is the parameter, data 2 = held, 1 = released. */
    const val SHUTTER_HALF = 0xD2C1
    const val SHUTTER_FULL = 0xD2C2

    /**
     * Compositor's host-side package handle. The ZV-E10 on this PTP session answers it with
     * `0x2009`; its finished shot lives in the RAM object `0xFFFFC001` instead.
     */
    const val CAPTURED_IMAGE_OBJECT = 0xFFFFC003.toInt()
    const val PROP_ISO = 0xD21E
    const val PROP_EXPOSURE_COMPENSATION = 0x5010

    val knownProperties: Map<Int, String> = mapOf(
        0x5001 to "battery", 0x5005 to "white-balance", 0x5007 to "f-number",
        0x500A to "focus-mode", 0x500C to "focus-metering", 0x500E to "exposure-program",
        0x5010 to "exposure-compensation",
        0xD20D to "shutter-speed", 0xD215 to "last-captured-handle", 0xD21E to "iso",
        0xD221 to "live-view-status", 0xD222 to "sdio-media-profile",
        0xD269 to "still-file-format", 0xD26A to "live-view-quality",
        0xD2C1 to "white-balance-mode", 0xD2C8 to "exposure-mode",
    )

    /** A PTP command container without its transaction ID, which the link fills in. */
    fun command(code: Int, vararg params: Int): ByteArray {
        val bytes = ByteArray(12 + params.size * 4)
        put32(bytes, 0, bytes.size)
        put16(bytes, 4, 1)
        put16(bytes, 6, code)
        params.forEachIndexed { index, value -> put32(bytes, 12 + index * 4, value) }
        return bytes
    }

    const val INVALID_OBJECT_HANDLE = 0x2009
    const val ACCESS_DENIED = 0x200F

    class DeviceInfo(
        val operations: Set<Int>,
        val properties: Set<Int>,
        val maker: String,
        val model: String,
        val version: String,
        val serial: String,
    ) {
        fun supports(code: Int): Boolean = operations.contains(code)
    }

    fun parseDeviceInfo(data: ByteArray): DeviceInfo {
        var offset = 8 // past the standard version, vendor extension ID and version
        offset = skipString(data, offset) // vendor extension description
        offset = minOf(offset + 2, data.size) // functional mode
        fun array16(): List<Int> {
            if (offset + 4 > data.size) return emptyList()
            val count = le32(data, offset)
            offset += 4
            if (count < 0 || count > 4096) return emptyList()
            val values = ArrayList<Int>(count)
            repeat(count) {
                if (offset + 2 > data.size) return values
                values += le16(data, offset)
                offset += 2
            }
            return values
        }
        val operations = array16().toSet()
        array16() // events
        val properties = array16().toSet()
        array16() // capture formats
        array16() // image formats
        val maker = readString(data, offset).also { offset = it.second }
        val model = readString(data, offset).also { offset = it.second }
        val version = readString(data, offset).also { offset = it.second }
        val serial = readString(data, offset).also { offset = it.second }
        return DeviceInfo(operations, properties, maker.first, model.first, version.first, serial.first)
    }

    fun propertyCount(data: ByteArray): Int = if (data.size >= 4) le32(data, 0) else 0

    /**
     * One descriptor of the property dump. Sony's layout is its own: code, type, GetSet, an
     * "enabled" byte, factory default, current value, form flag, then the form's payload. The
     * read-only properties (GetSet 0), 0xD215 among them, are ordinary entries here.
     */
    class Entry(val code: Int, val type: Int, val getSet: Int, val enabled: Int, val value: ByteArray)

    /**
     * Walks the dump the way Sony packs it (`ptp_unpack_Sony_DPD` in libgphoto2) and stops at
     * the first descriptor that does not fit. Enumeration payloads on this body carry their
     * count-and-values list twice - the same 15 values for white balance, the same 3 for the
     * media profile - so the second copy is only consumed when a valid descriptor or the end
     * of the dump follows it.
     */
    fun entries(data: ByteArray): List<Entry> {
        val result = ArrayList<Entry>()
        var offset = 8 // a 32-bit count and a zero word precede the descriptors
        while (offset + 8 <= data.size) {
            val code = le16(data, offset)
            val type = le16(data, offset + 2)
            val getSet = data[offset + 4].toInt() and 0xff
            val enabled = data[offset + 5].toInt() and 0xff
            if (type !in VALID_TYPES) return result
            var cursor = offset + 6
            val factory = valueSize(type, data, cursor)
            if (factory < 0) return result
            cursor += factory
            val current = valueSize(type, data, cursor)
            if (current < 0 || cursor + current > data.size) return result
            val value = data.copyOfRange(cursor, cursor + current)
            cursor += current
            if (cursor >= data.size) return result
            val form = data[cursor].toInt() and 0xff
            cursor += 1
            when (form) {
                0x01 -> {
                    val size = scalarSize(type)
                    if (size < 0 || cursor + 3 * size > data.size) return result
                    cursor += 3 * size
                }
                0x02 -> {
                    cursor = skipEnumList(type, data, cursor)
                    if (cursor < 0) return result
                    val repeated = skipEnumList(type, data, cursor)
                    if (repeated > 0 && (repeated == data.size || looksLikeEntry(data, repeated))) {
                        cursor = repeated
                    }
                }
                0x00 -> Unit
                0x03 -> {
                    if (cursor + 26 > data.size) return result
                    cursor += 26
                }
                else -> return result
            }
            result += Entry(code, type, getSet, enabled, value)
            offset = cursor
        }
        return result
    }

    /** The current value of one property; read-only entries are included. */
    fun currentProperty(data: ByteArray, code: Int): Prop? =
        entries(data).firstOrNull { it.code == code }?.let { Prop(it.code, it.type, it.value) }

    private fun skipEnumList(type: Int, data: ByteArray, at: Int): Int {
        val size = scalarSize(type)
        if (size < 0 || at + 2 > data.size) return -1
        val count = le16(data, at)
        if (count < 0 || count > 4_096) return -1
        val end = at + 2 + count * size
        return if (end > data.size) -1 else end
    }

    private fun looksLikeEntry(data: ByteArray, at: Int): Boolean {
        if (at + 8 > data.size) return false
        val code = le16(data, at)
        val type = le16(data, at + 2)
        val range = code in 0x5000..0x50FF || code in 0xD000..0xD2FF ||
            code in 0x9000..0x9FFF || code in 0xE000..0xE0FF
        return range && type in VALID_TYPES
    }

    private fun scalarSize(type: Int): Int = when (type) {
        0x0001, 0x0002 -> 1
        0x0003, 0x0004 -> 2
        0x0005, 0x0006 -> 4
        0x0007, 0x0008 -> 8
        0x0009, 0x000A -> 16
        else -> -1
    }

    private fun valueSize(type: Int, data: ByteArray, offset: Int): Int {
        val element = when (type) {
            0x4001 -> 1; 0x4002 -> 2; 0x4003 -> 4; 0x4004 -> 8; 0x4005, 0x4006 -> 16
            else -> 0
        }
        if (element > 0) {
            if (offset + 4 > data.size) return -1
            val count = le32(data, offset)
            if (count < 0 || count > 65_536) return -1
            return 4 + count * element
        }
        return scalarSize(type).takeIf { it > 0 }
            ?: when (type) {
                0xFFFF -> if (offset < data.size) 1 + (data[offset].toInt() and 0xff) * 2 else -1
                else -> -1
            }
    }

    private val VALID_TYPES = setOf(0x0001, 0x0002, 0x0003, 0x0004, 0x0005, 0x0006,
        0x0007, 0x0008, 0x0009, 0x000A, 0x4001, 0x4002, 0x4003, 0x4004, 0x4005, 0x4006, 0xFFFF)

    class Prop(val code: Int, val type: Int, val value: ByteArray) {
        fun intValue(): Long? = when (value.size) {
            1 -> value[0].toLong() and 0xff
            2 -> le16(value, 0).toLong()
            4 -> le32(value, 0).toLong()
            8 -> value.foldIndexed(0L) { index, total, byte ->
                total or ((byte.toLong() and 0xff) shl (8 * index))
            }
            else -> null
        }
    }

    /**
     * A live-view frame starts with two 32-bit values, where the JPEG begins and how long it
     * is, and pads the JPEG past its end marker (Compositor's `liveViewJPEG`). Bodies that
     * put the JPEG at offset 0 still pass the length check only by accident, so fall back to
     * scanning for the start marker.
     */
    fun liveViewJpeg(data: ByteArray): ByteArray? {
        if (data.size >= 8) {
            val offset = le32(data, 0)
            val length = le32(data, 4)
            if (length > 2 && offset >= 0 && offset <= data.size && length <= data.size - offset) {
                var jpeg = data.copyOfRange(offset, offset + length)
                for (index in jpeg.size - 2 downTo 0) {
                    if (jpeg[index] == 0xFF.toByte() && jpeg[index + 1] == 0xD9.toByte()) {
                        jpeg = jpeg.copyOfRange(0, index + 2)
                        break
                    }
                }
                if (jpeg.isNotEmpty()) return jpeg
            }
        }
        return jpeg(data)
    }

    /** The first JPEG in a payload, whatever header precedes it. */
    fun jpeg(data: ByteArray): ByteArray? {
        for (index in 0 until data.size - 1) {
            if (data[index] == 0xFF.toByte() && data[index + 1] == 0xD8.toByte()) {
                return data.copyOfRange(index, data.size)
            }
        }
        return null
    }

    private fun skipString(data: ByteArray, offset: Int): Int = readString(data, offset).second

    /** PTP string: one byte of length including the terminator, then UTF-16LE. */
    private fun readString(data: ByteArray, offset: Int): Pair<String, Int> {
        if (offset >= data.size) return "" to data.size
        val length = data[offset].toInt() and 0xff
        val end = offset + 1 + length * 2
        if (length == 0 || end > data.size) return "" to minOf(offset + 1, data.size)
        val text = String(data, offset + 1, length * 2 - 2, Charsets.UTF_16LE)
        return text to end
    }
}
