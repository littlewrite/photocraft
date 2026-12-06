package dev.photocraft.mobile.camera

import android.app.Activity
import android.app.PendingIntent
import android.content.Intent
import android.graphics.BitmapFactory
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.io.File
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date

/**
 * S7 spike: drive the Sony ZV-E10 from Android's USB host API.
 *
 * Pick the action by writing `capture` (or `props`, `dump`, `live`, `initiate`, `catalog`,
 * `all`) to `files/action.txt` before launching, because MIUI restores the activity with an
 * extra-less intent; the `--es action` extra still works when the intent survives. The log
 * goes to Logcat (`PCUsbProbe`) and to `files/camera-usb-probe.log`.
 */
class CameraUsbProbeActivity : Activity() {
    private val logLines = ArrayList<String>()
    private lateinit var logView: TextView
    private lateinit var manager: UsbManager
    private val handler = Handler(Looper.getMainLooper())
    private var permissionAttempts = 0
    private var waitAttempts = 0
    private var running = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        manager = getSystemService(USB_SERVICE) as UsbManager
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(32, 48, 32, 32)
        }
        root.addView(TextView(this).apply {
            text = "PhotoCraft · Sony USB probe (Android host)"
            textSize = 16f
        })
        root.addView(Button(this).apply {
            text = "Run again"
            setOnClickListener { runProbe() }
        })
        val scroll = ScrollView(this)
        logView = TextView(this).apply {
            typeface = android.graphics.Typeface.MONOSPACE
            textSize = 11f
            gravity = Gravity.START
        }
        scroll.addView(logView)
        root.addView(scroll, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f))
        setContentView(root)
        runProbe()
    }

    /** `am start` on a singleTop instance must re-read the new `action` extra. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        runProbe()
    }

    private fun runProbe() {
        permissionAttempts = 0
        val device = PtpUsbLink.find(manager)
        if (device == null) {
            // The body leaves the bus for a moment when the previous PTP session closes, so a
            // launch straight after one sees an empty device list.
            if (waitAttempts < 25) {
                waitAttempts += 1
                handler.postDelayed({ runProbe() }, 400)
                return
            }
            log("no Sony USB device attached (vendor 0x054C)")
            log("attached: " + (manager.deviceList.values.joinToString { d ->
                String.format("%04x:%04x", d.vendorId, d.productId)
            }.ifEmpty { "none" }))
            return
        }
        waitAttempts = 0
        log(String.format("found %s %04x:%04x", device.productName ?: device.deviceName,
            device.vendorId, device.productId))
        awaitPermission(device)
    }

    private fun awaitPermission(device: UsbDevice) {
        if (manager.hasPermission(device)) {
            startProbe(device)
            return
        }
        if (permissionAttempts == 0) {
            log("requesting USB permission…")
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
            val intent = Intent(ACTION_USB_PERMISSION).setPackage(packageName)
            manager.requestPermission(device, PendingIntent.getBroadcast(this, 0, intent, flags))
        }
        permissionAttempts += 1
        if (permissionAttempts > 30) {
            log("USB permission was not granted")
            return
        }
        handler.postDelayed({ awaitPermission(device) }, 500)
    }

    private fun startProbe(device: UsbDevice) {
        if (running) {
            log("probe already running")
            return
        }
        running = true
        // MIUI restores the activity with its original (extra-less) intent after an install,
        // so the action also lives in a file that `adb shell` can write before launching.
        val action = File(getExternalFilesDir(null), "action.txt")
            .takeIf { it.isFile }?.readText()?.trim()?.takeIf { it.isNotEmpty() }
            ?: intent?.getStringExtra("action")
            ?: "all"
        Thread {
            val started = System.currentTimeMillis()
            try {
                var attempt = 0
                while (true) {
                    attempt += 1
                    var link: PtpUsbLink? = null
                    var session: SonyUsbSession? = null
                    try {
                        link = PtpUsbLink.open(manager, device) { log(it) }
                        session = SonyUsbSession(link) { log(it) }
                        runFlow(session, action)
                        log("probe complete in ${System.currentTimeMillis() - started} ms")
                        return@Thread
                    } catch (error: IOException) {
                        if (attempt >= 2) throw error
                        // A body that aborted a live-view read leaves the OUT endpoint halted;
                        // a fresh claim is the only reset Android offers.
                        log("attempt $attempt failed (${error.message}); reopening the interface")
                    } finally {
                        runCatching { session?.closeSession() }
                        runCatching { link?.close() }
                    }
                    Thread.sleep(800)
                }
            } catch (error: Throwable) {
                log("probe failed: ${error.javaClass.simpleName}: ${error.message}")
                Log.e(TAG, "probe failed", error)
            } finally {
                running = false
            }
        }.start()
    }

    private fun runFlow(session: SonyUsbSession, action: String) {
        val info = session.handshake()
        log("device: ${info.maker} ${info.model} firmware ${info.version} serial ${info.serial}")
        log("operations: ${info.operations.size}; 0x9205=${info.supports(0x9205)} " +
            "0x9209=${info.supports(0x9209)} 0x1009=${info.supports(0x1009)} " +
            "0x9207=${info.supports(0x9207)} 0x100E=${info.supports(0x100E)}")
        // The settings the macOS probe writes before its first read also start live view.
        session.configureForProperties()
        if (action == "dump") {
            val blob = session.readProperties()
            File(getExternalFilesDir(null), "properties.bin").writeBytes(blob)
            session.dumpProperties(blob)
        }
        if (action == "all" || action == "props") {
            session.logKnownProperties(session.readProperties())
            if (action == "all") writeRoundTrip(session)
        }
        if (action == "all" || action == "live") {
            val frame = session.firstLiveViewFrame()
            if (frame == null) {
                log("live view: no JPEG in either answer")
            } else {
                val path = File(getExternalFilesDir(null), "liveview.jpg")
                path.writeBytes(frame)
                val bounds = BitmapFactory.decodeByteArray(frame, 0, frame.size)?.let {
                    "${it.width}×${it.height}"
                } ?: "unreadable"
                log("live view: JPEG ${frame.size} bytes, $bounds -> $path")
            }
        }
        if (action == "initiate") {
            saveCapture(session.initiateCapture(), "initiate")
        }
        if (action == "catalog") {
            val file = session.newestObject()
            if (file == null) {
                log("catalog: no file")
            } else {
                val folder = File(getExternalFilesDir(null), "capture").apply { mkdirs() }
                val path = File(folder, file.name)
                path.writeBytes(file.data)
                val bounds = BitmapFactory.decodeFile(path.absolutePath)?.let {
                    "${it.width}×${it.height}"
                } ?: "not a JPEG or unreadable"
                log("catalog: saved ${path.path} (${file.data.size} bytes, $bounds)")
            }
        }
        if (action == "capture") {
            saveCapture(session.capture(), "capture")
        }
    }

    private fun saveCapture(captured: SonyUsbSession.CapturedFile?, label: String) {
        if (captured == null) {
            log("$label: no file from the body")
            return
        }
        val folder = File(getExternalFilesDir(null), "capture").apply { mkdirs() }
        val path = File(folder, captured.name)
        path.writeBytes(captured.data)
        val bounds = BitmapFactory.decodeFile(path.absolutePath)?.let {
            "${it.width}×${it.height}"
        } ?: "not a JPEG or unreadable"
        log("$label: saved ${path.path} (${captured.data.size} bytes, $bounds)")
    }

    /** Writes and restores a setting, proving the write path by read-back, as on macOS. */
    private fun writeRoundTrip(session: SonyUsbSession) {
        val before = SonyPtp.currentProperty(session.readProperties(), SonyPtp.PROP_LIVE_VIEW_QUALITY)
            ?: return
        log("write test: live-view quality ${before.intValue()}")
        session.writeProperty(SonyPtp.PROP_LIVE_VIEW_QUALITY, "live-view-quality", byteArrayOf(1))
        val changed = SonyPtp.currentProperty(session.pollProperty(SonyPtp.PROP_LIVE_VIEW_QUALITY, byteArrayOf(1)) ?: ByteArray(0), SonyPtp.PROP_LIVE_VIEW_QUALITY)
        log("   read-back after 1: ${changed?.intValue()}")
        session.writeProperty(SonyPtp.PROP_LIVE_VIEW_QUALITY, "live-view-quality", before.value)
        val restored = SonyPtp.currentProperty(session.pollProperty(SonyPtp.PROP_LIVE_VIEW_QUALITY, before.value) ?: ByteArray(0), SonyPtp.PROP_LIVE_VIEW_QUALITY)
        log("   restored: ${restored?.intValue()}")
    }

    private fun log(line: String) {
        Log.i(TAG, line)
        runOnUiThread {
            logLines += line
            logView.text = logLines.joinToString("\n")
        }
        val stamp = SimpleDateFormat("HH:mm:ss", java.util.Locale.US).format(Date())
        runCatching {
            getExternalFilesDir(null)?.mkdirs()
            File(getExternalFilesDir(null), "camera-usb-probe.log").appendText("$stamp $line\n")
        }
    }

    private companion object {
        const val TAG = "PCUsbProbe"
        const val ACTION_USB_PERMISSION = "dev.photocraft.mobile.USB_PERMISSION"
    }
}
