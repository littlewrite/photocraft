package dev.photocraft.mobile.camera

/**
 * The Sony command sequence that the macOS and iOS spikes proved, over the
 * Android USB link: live view, properties, and a full press-and-fetch capture.
 */
class SonyUsbSession(private val link: PtpUsbLink, private val log: (String) -> Unit) {

    /** Sony serves live view on this object handle; 0x1009 fills a 1024x576 JPEG. */
    private val LIVE_VIEW_OBJECT = 0xFFFFC002.toInt()

    /**
     * PTP session first: without OpenSession every vendor operation answers 0x2003
     * (Session Not Open). ImageCaptureCore does this for us on Apple hosts.
     */
    fun openSession() {
        val result = call(SonyPtp.OPEN_SESSION, "OpenSession", intArrayOf(1))
        // 0x201E SessionAlreadyOpen: the body outlived the previous host process; reuse it.
        if (!result.isOkay && result.code != 0x201E) {
            throw IllegalStateException("OpenSession answered ${result.status}")
        }
    }

    fun closeSession() {
        call(SonyPtp.CLOSE_SESSION, "CloseSession")
    }

    fun handshake(): SonyPtp.DeviceInfo {
        openSession()
        val opening = call(SonyPtp.GET_DEVICE_INFO, "GetDeviceInfo")
        if (!opening.isOkay) throw IllegalStateException("GetDeviceInfo answered ${opening.status}")
        sdio(1)
        sdio(2)
        val second = call(SonyPtp.GET_DEVICE_INFO, "GetDeviceInfo (2)")
        if (!second.isOkay) throw IllegalStateException("second GetDeviceInfo answered ${second.status}")
        // SDIO 3 only succeeds once the body has answered the extended-info request.
        call(SonyPtp.EXTENDED_DEVICE_INFO, "ExtendedDeviceInfo", intArrayOf(0x12C, 1))
        sdio(3)
        return SonyPtp.parseDeviceInfo(second.data)
    }

    private fun sdio(phase: Int) {
        call(SonyPtp.SDIO_CONNECT, "SDIO $phase", intArrayOf(phase, 0, 0))
    }

    /**
     * The settings macOS writes before its first read: live-view quality High (0xD26A=2,
     * 1024x576) and the store destination the property list expects (0xD222=0x11).
     */
    fun configureForProperties() {
        call(SonyPtp.SET_DEVICE_PROP_VALUE, "LiveView quality 0xD26A=2",
            intArrayOf(SonyPtp.PROP_LIVE_VIEW_QUALITY), byteArrayOf(2, 0))
        call(SonyPtp.SET_DEVICE_PROP_VALUE, "Store 0xD222=0x11",
            intArrayOf(SonyPtp.PROP_SDIO_MEDIA_PROFILE), byteArrayOf(0x11, 0))
    }

    fun readProperties(): ByteArray {
        val result = call(SonyPtp.GET_ALL_DEVICE_PROPERTY_INFO, "GetAllDevicePropertyInfo")
        if (!result.isOkay) throw IllegalStateException("0x9209 answered ${result.status}")
        return result.data
    }

    fun logKnownProperties(data: ByteArray) {
        log("properties: ${SonyPtp.propertyCount(data)} descriptors, ${data.size} bytes")
        for ((code, name) in SonyPtp.knownProperties) {
            val property = SonyPtp.currentProperty(data, code) ?: continue
            val value = property.intValue()?.toString() ?: hex(property.value, 8)
            log(String.format("   %-24s 0x%04x = %s", name, code, value))
        }
    }

    /** Every descriptor in the dump, for checking what the body really reports. */
    fun dumpProperties(data: ByteArray) {
        val entries = SonyPtp.entries(data)
        log("dump: ${entries.size} properties, ${data.size} bytes")
        for (entry in entries) {
            log(String.format("   0x%04x type=0x%04x getSet=%d value=%s",
                entry.code, entry.type, entry.getSet, hex(entry.value, 12)))
        }
    }

    fun writeProperty(code: Int, name: String, value: ByteArray): PtpResult {
        val result = call(SonyPtp.SET_DEVICE_PROP_VALUE, "$name=${hex(value, 8)}", intArrayOf(code), value)
        log("   write ${result.status}")
        return result
    }

    /** Reads the property list until [code] reports [target]; the body applies writes late. */
    fun pollProperty(code: Int, target: ByteArray, attempts: Int = 12): ByteArray? {
        repeat(attempts) { attempt ->
            Thread.sleep(250)
            val properties = runCatching { readProperties() }.getOrNull() ?: return null
            val current = SonyPtp.currentProperty(properties, code)?.value
            if (current != null && current.contentEquals(target)) return properties
            if (attempt == attempts - 1) return properties
        }
        return null
    }

    /**
     * The live-view object is `GetObject 0x1009` on handle 0xFFFFC002, described with
     * `GetObjectInfo 0x1008` first.
     *
     * A freshly opened session answers `0x2009 InvalidObjectHandle` for up to a second while
     * the stream starts, then `0x200F AccessDenied` with a 16-byte placeholder per request
     * until the first frame exists. libgphoto2 polls that pair for up to 50 tries and notes
     * the state can persist for a second on the ZV-1; we allow longer and keep both codes
     * as "not ready", never as transport failures.
     */
    fun firstLiveViewFrame(): ByteArray? {
        repeat(MAX_LIVE_VIEW_POLLS) { attempt ->
            val number = attempt + 1
            val described = call(SonyPtp.GET_OBJECT_INFO, "GetObjectInfo(live view) #$number",
                intArrayOf(LIVE_VIEW_OBJECT))
            if (described.code == SonyPtp.INVALID_OBJECT_HANDLE) {
                Thread.sleep(50)
                return@repeat
            }
            val frame = call(SonyPtp.GET_OBJECT, "GetObject(live view) #$number",
                intArrayOf(LIVE_VIEW_OBJECT))
            if (frame.isOkay) {
                SonyPtp.liveViewJpeg(frame.data)?.let {
                    log("live view: frame ${frame.data.size} bytes on poll $number")
                    return it
                }
                log("live view: ${frame.data.size}-byte answer had no JPEG")
            }
            if (frame.code != SonyPtp.ACCESS_DENIED) {
                log("live view: ${frame.status} is not a wait state; retrying anyway")
            }
            Thread.sleep(if (frame.code == SonyPtp.ACCESS_DENIED) 20 else 50)
        }
        log("live view: no frame after $MAX_LIVE_VIEW_POLLS polls")
        return null
    }

    /**
     * Sony's own capture order for the ZV-E10, which libgphoto2 names explicitly: three seconds
     * of polling after the session opens (events and the property dump), drain any leftover RAM
     * image, half-press `0xD2C1=2`, full-press `0xD2C2=2`, both over `0x9207 ControlDevice`, hold
     * until focus (`0xD213` = 2/3) or one second, release both, then wait for the shot and fetch
     * it from the RAM object `0xFFFFC001`.
     */
    fun capture(timeoutMillis: Int = 40_000): CapturedFile? {
        // A previous host that died mid-press leaves the body holding the button, and every
        // later press is then ignored. Releasing both first makes the state known.
        releaseShutter()
        waitForBody()
        // RAW+JPEG pairs put the ARW in the RAM object; a JPEG is what this spike checks.
        writeProperty(SonyPtp.PROP_STILL_FILE_FORMAT, "file format 0xD269=2", byteArrayOf(2))
        clearRamImage()
        try {
            log("capture: half press")
            setShutter(SonyPtp.SHUTTER_HALF, 2)
            Thread.sleep(300)
            log("capture: full press")
            setShutter(SonyPtp.SHUTTER_FULL, 2)
            val focusDeadline = System.currentTimeMillis() + 1_000
            while (System.currentTimeMillis() < focusDeadline) {
                drainEvents()
                val focus = runCatching {
                    SonyPtp.currentProperty(readProperties(), SonyPtp.PROP_FOCUS_FOUND)?.intValue()
                }.getOrNull()
                if (focus == 2L || focus == 3L) {
                    log("capture: focus found")
                    break
                }
                Thread.sleep(80)
            }
            log("capture: release")
        } finally {
            releaseShutter()
        }
        return awaitImage(timeoutMillis)
    }

    private fun releaseShutter() {
        setShutter(SonyPtp.SHUTTER_FULL, 1)
        setShutter(SonyPtp.SHUTTER_HALF, 1)
    }

    /** Reads whatever the body queued on its interrupt endpoint without blocking the flow. */
    private fun drainEvents() {
        while (true) {
            val event = runCatching { link.readEvent(50) }.getOrNull() ?: return
            val code = le16(event, 6)
            val params = (event.size - 12) / 4
            log(String.format("capture: event 0x%04x with %d parameter(s)", code, params))
        }
    }

    /**
     * For three seconds after the session opens the body refuses to shoot; libgphoto2 spends
     * that time polling the property dump, which is also what keeps its event queue moving.
     */
    private fun waitForBody() {
        log("capture: polling for 3 s while the body wakes up")
        val until = System.currentTimeMillis() + 3_000
        while (System.currentTimeMillis() < until) {
            runCatching { readProperties() }
            Thread.sleep(200)
        }
    }

    /**
     * RAM keeps a previous shot across a failed transfer, and the body then reports it as the
     * newest image the moment a new capture starts. Read and discard `0x8001` (one image in
     * memory) until 0xD215 drops below the ready marker, exactly as libgphoto2 does.
     */
    private fun clearRamImage() {
        repeat(4) {
            val value = runCatching {
                SonyPtp.currentProperty(readProperties(), SonyPtp.PROP_LAST_CAPTURED_HANDLE)?.intValue()
            }.getOrNull()
            log("capture: 0xD215 before = $value")
            if (value == null || value < 0x8000) return
            if (value == 0x8001L) {
                call(SonyPtp.GET_OBJECT, "discard stale RAM image", intArrayOf(RAM_IMAGE_OBJECT))
            } else {
                return
            }
        }
    }

    /** Standard PTP capture, kept as a diagnostic for a body that ignores the shutter property. */
    fun initiateCapture(timeoutMillis: Int = 40_000): CapturedFile? {
        waitForBody()
        val result = call(SonyPtp.INITIATE_CAPTURE, "InitiateCapture", intArrayOf(0, 0))
        log("capture: InitiateCapture ${result.status}")
        return awaitImage(timeoutMillis)
    }

    /**
     * `0xD215` below 0x8000 means the body is still writing; at 0x8000 and above a shot is in
     * RAM. libgphoto2 fetches it as object `0xFFFFC001`; Compositor's working USB driver instead
     * reads the host package at `0xFFFFC003`, whose header names the JPEG inside it. Both are
     * asked for here, and the file is the first one that parses.
     */
    private fun awaitImage(timeoutMillis: Int): CapturedFile? {
        val deadline = System.currentTimeMillis() + timeoutMillis
        var lastValue = -1L
        var lastPackageLog = 0L
        while (System.currentTimeMillis() < deadline) {
            val value = runCatching {
                SonyPtp.currentProperty(readProperties(), SonyPtp.PROP_LAST_CAPTURED_HANDLE)
                    ?.intValue()
            }.getOrNull()
            if (value != null && value != lastValue) {
                log("capture: 0xD215 = $value")
                lastValue = value
            }
            val info = ramObjectInfo()
            if (info != null) {
                log("capture: RAM object ${info.name}, ${info.size} bytes, format 0x%04x"
                    .format(info.format))
                val objectData = call(SonyPtp.GET_OBJECT, "GetObject 0xFFFFC001",
                    intArrayOf(RAM_IMAGE_OBJECT))
                if (objectData.isOkay && objectData.data.isNotEmpty()) {
                    log(String.format("capture: %s, %d bytes, format 0x%04x",
                        info.name, objectData.data.size, info.format))
                    return CapturedFile(objectData.data, info.name, info.format)
                }
                log("capture: GetObject 0xFFFFC001 ${objectData.status}")
            }
            // Compositor reads this handle after the press without waiting on 0xD215.
            val now = System.currentTimeMillis()
            if (now - lastPackageLog > 1_000) {
                lastPackageLog = now
                val packageResult = call(SonyPtp.GET_OBJECT, "GetObject 0xFFFFC003",
                    intArrayOf(HOST_PACKAGE_OBJECT))
                if (packageResult.isOkay && packageResult.data.isNotEmpty()) {
                    parseCapturedFile(packageResult.data)?.let {
                        log(String.format("capture: host package %s, %d bytes, format 0x%04x",
                            it.name, it.data.size, it.format))
                        return it
                    }
                    log("capture: host package had no file (${packageResult.data.size} bytes)")
                }
            }
            Thread.sleep(400)
        }
        log("capture: no new image after ${timeoutMillis / 1000} s")
        return null
    }

    private fun ramObjectInfo(): ObjectInfo? {
        val info = call(SonyPtp.GET_OBJECT_INFO, "GetObjectInfo 0xFFFFC001",
            intArrayOf(RAM_IMAGE_OBJECT))
        return if (info.isOkay) parseObjectInfo(info.data) else null
    }

    private fun setShutter(code: Int, value: Int): PtpResult =
        call(SonyPtp.CONTROL_DEVICE, String.format("Shutter 0x%04x=%d", code, value),
            intArrayOf(code), byteArrayOf(value.toByte(), 0))

    /**
     * A body in PC Remote mode hides its card until Sony's contents-transfer mode is on
     * (`0x9212 [2, 1, 0]`). Then standard storage commands list the shots and the newest
     * handle is fetched with `GetObject`, which is also where a full-size file arrives.
     */
    fun newestObject(): CapturedFile? {
        val mode = call(SonyPtp.SET_CONTENTS_TRANSFER_MODE, "ContentsTransferMode on",
            intArrayOf(2, 1, 0))
        log("   contents transfer mode ${mode.status}")
        runCatching {
            SonyPtp.currentProperty(readProperties(), SonyPtp.PROP_LAST_CAPTURED_HANDLE)?.let {
                log("   0xD215 last captured handle = ${it.intValue() ?: hex(it.value, 4)}")
            }
        }
        val storages = call(SonyPtp.GET_STORAGE_IDS, "GetStorageIDs")
        if (!storages.isOkay || storages.data.size < 4) {
            log("   GetStorageIDs ${storages.status}; no card catalog")
            return null
        }
        val count = le32(storages.data, 0)
        log("   storages: $count")
        var newest = 0
        for (index in 0 until count.coerceAtMost(8)) {
            val storage = le32(storages.data, 4 + index * 4)
            val handles = call(SonyPtp.GET_OBJECT_HANDLES, "GetObjectHandles 0x${storage.toString(16)}",
                intArrayOf(storage, 0, 0))
            if (!handles.isOkay || handles.data.size < 4) {
                log("   handles ${handles.status}")
                continue
            }
            val total = le32(handles.data, 0)
            log("   handles: $total")
            for (objectIndex in 0 until total.coerceAtMost(4096)) {
                val handle = le32(handles.data, 4 + objectIndex * 4)
                if (handle > newest) newest = handle
            }
        }
        if (newest == 0) {
            log("   no object handles")
            return null
        }
        val info = call(SonyPtp.GET_OBJECT_INFO, "GetObjectInfo 0x${newest.toString(16)}",
            intArrayOf(newest))
        val parsed = if (info.isOkay) parseObjectInfo(info.data) else null
        if (parsed != null) {
            log("   newest: ${parsed.name}, format 0x%04x, ${parsed.size} bytes".format(parsed.format))
        }
        val objectData = call(SonyPtp.GET_OBJECT, "GetObject 0x${newest.toString(16)}",
            intArrayOf(newest))
        if (!objectData.isOkay) {
            log("   GetObject ${objectData.status}")
            return null
        }
        val name = parsed?.name?.takeIf { it.isNotEmpty() } ?: "object-$newest.jpg"
        log("   fetched ${objectData.data.size} bytes")
        return CapturedFile(objectData.data, name, parsed?.format ?: 0)
    }

    class ObjectInfo(val name: String, val format: Int, val size: Int)

    /** Standard PTP ObjectInfo: format at 4, compressed size at 8, filename at 0x34. */
    private fun parseObjectInfo(data: ByteArray): ObjectInfo? {
        if (data.size < 0x35) return null
        val format = le16(data, 4)
        val size = le32(data, 8)
        val length = data[0x34].toInt() and 0xff
        val name = if (length in 1..255 && 0x35 + length * 2 <= data.size) {
            val units = CharArray(length) { index -> le16(data, 0x35 + index * 2).toChar() }
            String(units).replace("\u0000", "")
        } else {
            ""
        }
        return ObjectInfo(name, format, size)
    }

    class CapturedFile(val data: ByteArray, val name: String, val format: Int)

    /**
     * The package starts with where the file starts, how long it is, and where its ObjectInfo
     * starts; the name is a PTP string at ObjectInfo + 0x34, the format at ObjectInfo + 4.
     */
    private fun parseCapturedFile(packageData: ByteArray): CapturedFile? {
        if (packageData.size < 12) return null
        val offset = le32(packageData, 0)
        val length = le32(packageData, 4)
        val info = le32(packageData, 8)
        if (length <= 0 || offset < 0 || offset > packageData.size || length > packageData.size - offset) {
            return null
        }
        if (info < 0 || info + 0x35 > packageData.size) return null
        val format = le16(packageData, info + 4)
        val nameLength = packageData[info + 0x34].toInt() and 0xff
        val name = if (nameLength in 1..255 && info + 0x35 + nameLength * 2 <= packageData.size) {
            val units = CharArray(nameLength) { index ->
                le16(packageData, info + 0x35 + index * 2).toChar()
            }
            String(units).replace("\u0000", "")
        } else {
            ""
        }
        return CapturedFile(packageData.copyOfRange(offset, offset + length),
            name.ifEmpty { "captured.jpg" }, format)
    }

    private fun call(code: Int, label: String, params: IntArray = intArrayOf(), outData: ByteArray? = null): PtpResult {
        val result = link.transact(SonyPtp.command(code, *params), outData)
        log(String.format("← %-40s %s, %d bytes", label, result.status, result.data.size))
        return result
    }
}

private const val MAX_LIVE_VIEW_POLLS = 120

/** The RAM object a ZV-E10 publishes a finished shot at, and the host package Compositor reads. */
private const val RAM_IMAGE_OBJECT = 0xFFFFC001.toInt()
private const val HOST_PACKAGE_OBJECT = 0xFFFFC003.toInt()
