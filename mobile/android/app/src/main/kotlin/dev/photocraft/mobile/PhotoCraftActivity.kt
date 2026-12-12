package dev.photocraft.mobile

import android.Manifest
import android.app.AlertDialog
import android.content.pm.PackageManager
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.util.Log
import android.provider.MediaStore
import android.widget.Toast
import java.io.File
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.ui.graphics.Color
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import dev.crossswiftui.android.SwiftUIComposeHost
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.Face
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.face.FaceDetectorOptions
import com.google.mlkit.vision.pose.Pose
import com.google.mlkit.vision.pose.PoseDetection
import com.google.mlkit.vision.pose.PoseLandmark
import com.google.mlkit.vision.pose.defaults.PoseDetectorOptions
import com.google.mlkit.vision.segmentation.Segmentation
import com.google.mlkit.vision.segmentation.SegmentationMask
import com.google.mlkit.vision.segmentation.selfie.SelfieSegmenterOptions
import org.json.JSONArray
import org.json.JSONObject
import java.nio.ByteBuffer

class PhotoCraftActivity : ComponentActivity() {
    private lateinit var host: SwiftUIComposeHost
    private val localCamera by lazy { LocalCamera(this) }

    /// Test-only Compose controls (pickers, fixtures, crash probes). The
    /// product path shows the editor chrome only; `pcDebug 1` brings the
    /// harness back for scripted runs.
    private var showDebugControls = false

    /// Set by the camera page's album button. The next photo-picker result is
    /// placed into the open project instead of being opened as a document.
    private var placePhotoAsLayer = false
    private var importingToLibrary = false

    // ML Kit runs on the snapshot the engine already composited; nothing here
    // touches the document. The accurate face model and the bundled pose model
    // keep the app independent of Google Play services.
    private val faceDetector by lazy {
        FaceDetection.getClient(
            FaceDetectorOptions.Builder()
                .setPerformanceMode(FaceDetectorOptions.PERFORMANCE_MODE_ACCURATE)
                .build()
        )
    }
    private val poseDetector by lazy {
        PoseDetection.getClient(
            PoseDetectorOptions.Builder()
                .setDetectorMode(PoseDetectorOptions.SINGLE_IMAGE_MODE)
                .build()
        )
    }
    // Bundled selfie model: one confidence per pixel, no Play services.
    private val subjectSegmenter by lazy {
        Segmentation.getClient(
            SelfieSegmenterOptions.Builder()
                .setDetectorMode(SelfieSegmenterOptions.SINGLE_IMAGE_MODE)
                .build()
        )
    }

    private val pickDocument =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri != null) openPicked(uri, approved = false)
        }

    private val pickBatchPhotos =
        registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
            val toLibrary = importingToLibrary
            importingToLibrary = false
            if (uris.isEmpty()) {
                nativeBatchPicked(JSONObject().put("paths", JSONArray()).put("library", toLibrary).toString())
            } else if (uris.size > 256) {
                nativeBatchPicked(JSONObject().put("paths", JSONArray()).put("library", toLibrary)
                    .put("error", "Select at most 256 photos.").toString())
            } else {
                val root = File(filesDir, "BatchSources/${java.util.UUID.randomUUID()}")
                // Copy providers off the main thread; keep only app-owned paths
                // after the picker's temporary read grants expire.
                Thread({
                    val paths = JSONArray()
                    val failures = mutableListOf<String>()
                    uris.forEachIndexed { index, uri ->
                        var name = "photo.jpg"
                        try {
                            name = displayName(uri).ifBlank { "photo.jpg" }
                            val folder = File(root, index.toString())
                            check(folder.mkdirs()) { "Cannot create import folder" }
                            val target = File(folder, File(name).name)
                            contentResolver.openInputStream(uri)?.use { input ->
                                target.outputStream().use { output -> input.copyTo(output) }
                            } ?: error("Cannot read photo")
                            makeThumbnail(target)
                            paths.put(target.absolutePath)
                        } catch (error: Exception) {
                            failures.add("$name: ${error.message}")
                        }
                    }
                    val payload = JSONObject().put("paths", paths).put("library", toLibrary)
                        .put("output", File(filesDir, "BatchResults").absolutePath)
                        .put("error", failures.joinToString("\n")).toString()
                    runOnUiThread { nativeBatchPicked(payload) }
                }, "photocraft-batch-import").start()
            }
        }

    private val saveDocument =
        registerForActivityResult(ActivityResultContracts.CreateDocument("application/octet-stream")) { uri ->
            if (uri == null) return@registerForActivityResult
            try {
                // The engine writes through a duplicate of this descriptor.
                contentResolver.openFileDescriptor(uri, "wt")?.use { descriptor ->
                    val result = nativeSavePcraftFd(descriptor.fd)
                    Log.i("PhotoCraftSave", "saved $uri -> $result")
                } ?: Log.e("PhotoCraftSave", "no descriptor for $uri")
            } catch (error: Exception) {
                Log.e("PhotoCraftSave", "save failed", error)
            }
        }

    /// Android 13's out-of-process picker grants one image without a library
    /// permission. Older releases use the platform content picker, still
    /// without broad storage access.
    private val pickPhotoModern =
        registerForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
            pickedPhoto(uri)
        }

    private val pickPhotoLegacy =
        registerForActivityResult(ActivityResultContracts.GetContent()) { uri ->
            pickedPhoto(uri)
        }

    /// CameraX needs the runtime permission on API 23+; the first 本机 attempt
    /// asks for it, and a grant starts the session the page already switched to.
    private val requestCameraPermission =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
            if (granted) {
                localCamera.startAfterPermission()
            } else {
                localCamera.startAfterPermissionDenied()
            }
        }

    /// The legacy `pcAction ai-mask` probe applies the mask as soon as it is
    /// ready. The product path leaves the mask in the job and the AI sheet's
    /// 生成蒙版 button applies it.
    private var autoApplySubjectMask = false
    private var autoApplySubjectSelection = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showDebugControls = intent.getBooleanExtra("pcDebug", false)
        nativeAiBridgeInit()
        backfillThumbnails()
        if (intent.getBooleanExtra("pcCapacityFlow", false)) {
            intent.removeExtra("pcCapacityFlow")
            runCapacityFlow(intent.getStringExtra("pcOpenPath") ?: "/data/local/tmp/capacity.pcraft")
        }
        val opensEditor = showDebugControls || intent.hasExtra("pcAction") || intent.hasExtra("pcOpenPath") ||
            intent.hasExtra("pcImportPath") || intent.hasExtra("pcCameraHost")
        host = SwiftUIComposeHost(nativeCreate(filesDir.absolutePath, opensEditor))
        setContent {
            val colors = if (isSystemInDarkTheme()) {
                darkColorScheme(primary = Color(0xFFF2F2F7), onPrimary = Color(0xFF1C1C1E),
                    secondary = Color(0xFFB8B8BD), surface = Color(0xFF171717),
                    background = Color(0xFF171717))
            } else {
                lightColorScheme(primary = Color(0xFF1C1C1E), onPrimary = Color.White,
                    secondary = Color(0xFF3A3A3C), surface = Color.White,
                    background = Color.White)
            }
            MaterialTheme(colorScheme = colors) {
                BackHandler { if (!nativeNavigateBack()) finish() }
                Surface(Modifier.fillMaxSize()) {
                    FoldSafeHost(this@PhotoCraftActivity) {
                        // The manifest asks for adjustResize, so the window
                        // itself shrinks for the keyboard. Reserving the inset
                        // here as well subtracted it twice and squeezed the
                        // panel to a third of its height.
                        Box(Modifier.fillMaxSize()) {
                            // CrossSwift measures its root inside safeDrawing already.
                            // Padding here would reserve the system bars a second time.
                            host.Content(Modifier.fillMaxSize())
                            if (showDebugControls) {
                            Button(
                                onClick = { pickDocument.launch(arrayOf("*/*")) },
                                modifier = Modifier
                                    .align(Alignment.BottomEnd)
                                    .padding(24.dp)
                            ) {
                                Text("Pick .pcraft")
                            }
                            Button(
                                onClick = {
                                    val file = java.io.File(cacheDir, "studio.pcraft")
                                    if (!file.exists() || file.length() == 0L) {
                                        assets.open("studio.pcraft").use { input ->
                                            file.outputStream().use { output -> input.copyTo(output) }
                                        }
                                    }
                                    val result = nativePickedDocument(file.absolutePath)
                                    Log.i("PhotoCraftPick", "studio -> $result")
                                },
                                modifier = Modifier
                                    .align(Alignment.BottomStart)
                                    .padding(24.dp)
                            ) {
                                Text("Studio project")
                            }
                            Row(
                                modifier = Modifier
                                    .align(Alignment.BottomCenter)
                                    .padding(24.dp)
                            ) {
                                Button(onClick = { saveDocument.launch("studio-out.pcraft") }) {
                                    Text("Save .pcraft")
                                }
                                Spacer(Modifier.width(8.dp))
                                Button(onClick = {
                                    // Round-trip without the picker: save to cache, then
                                    // reopen that exact file through the engine.
                                    val file = java.io.File(cacheDir, "studiosave.pcraft")
                                    val saved = android.os.ParcelFileDescriptor.open(
                                        file,
                                        android.os.ParcelFileDescriptor.MODE_CREATE or
                                            android.os.ParcelFileDescriptor.MODE_WRITE_ONLY
                                    ).use { out -> nativeSavePcraftFd(out.fd) }
                                    val reopened = if (saved == 0) nativePickedDocument(file.absolutePath) else -1
                                    Log.i("PhotoCraftSave", "savetest saved=$saved bytes=${file.length()} reopened=$reopened")
                                }) {
                                    Text("SaveTest")
                                }
                            }
                            Row(
                                modifier = Modifier
                                    .align(Alignment.TopEnd)
                                    .windowInsetsPadding(WindowInsets.statusBars)
                                    .padding(12.dp)
                            ) {
                                Button(onClick = { nativeCrashRust() }) { Text("Crash Rust") }
                                Spacer(Modifier.width(8.dp))
                                Button(onClick = { nativeCrashSwift() }) { Text("Crash Swift") }
                                Spacer(Modifier.width(8.dp))
                                Button(onClick = {
                                    val contained = nativePanicRust() == 1
                                    Toast.makeText(
                                        this@PhotoCraftActivity,
                                        if (contained) "panic contained" else "panic probe failed",
                                        Toast.LENGTH_SHORT
                                    ).show()
                                }) { Text("Panic Rust") }
                            }
                            }
                        }
                    }
                }
            }
        }
        runIntentAction(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra("pcCapacityFlow", false)) {
            intent.removeExtra("pcCapacityFlow")
            runCapacityFlow(intent.getStringExtra("pcOpenPath") ?: "/data/local/tmp/capacity.pcraft")
            return
        }
        runIntentAction(intent)
    }

    /**
     * Test hook: `am start ... -e pcOpenPath <path> -e pcAction ai-mask` opens a
     * project and starts the subject job once the engine has a document. The
     * panel's Subject button goes through the same job path. Extras are cleared
     * so a configuration change cannot replay the action.
     */
    private fun runIntentAction(intent: Intent) {
        // Headless Wi-Fi camera check: `-e pcCameraHost 192.168.31.32 [-e pcCameraLive true]`
        // runs camera.open against a real body and logs the resulting state.
        val cameraHost = intent.getStringExtra("pcCameraHost")
        if (cameraHost != null) {
            intent.removeExtra("pcCameraHost")
            val live = intent.getBooleanExtra("pcCameraLive", false)
            intent.removeExtra("pcCameraLive")
            val guid = intent.getStringExtra("pcCameraGuid")
            intent.removeExtra("pcCameraGuid")
            val capture = intent.getBooleanExtra("pcCameraCapture", false)
            intent.removeExtra("pcCameraCapture")
            runCameraProbe(cameraHost, live, guid, capture, 0)
            return
        }
        val action = intent.getStringExtra("pcAction") ?: return
        val path = intent.getStringExtra("pcOpenPath")
        val importPath = intent.getStringExtra("pcImportPath")
        intent.removeExtra("pcOpenPath")
        intent.removeExtra("pcAction")
        intent.removeExtra("pcImportPath")
        if (importPath != null) {
            importWhenReady(importPath, 0)
            return
        }
        if (path == null) {
            // A follow-up launch on the running app: act on the document the
            // previous launch left open (the move gesture test does this).
            Handler(mainLooper).postDelayed({
                when (action) {
                    "inspect" -> nativeExecute("layer.list", "{\"flat\":true}")
                    "layers" -> runLayersScript()
                    "adjust" -> {
                        val file = java.io.File(cacheDir, "studio.pcraft")
                        if (!file.exists() || file.length() == 0L) {
                            assets.open("studio.pcraft").use { input ->
                                file.outputStream().use { output -> input.copyTo(output) }
                            }
                        }
                        nativePickedDocument(file.absolutePath)
                        Handler(mainLooper).postDelayed({ runAdjustScript() }, 800)
                    }
                    "undo" -> {
                        nativeExecute("edit.undo", "{}")
                        nativeExecute("layer.list", "{\"flat\":true}")
                    }
                    "snapshot" -> saveMaskEvidence("doc.png")
                    "select-red" -> {
                        nativeExecute("layer.list", "{\"flat\":true}")
                        nativeExecute("layer.select", "{\"layer\":3}")
                    }
                    else -> Log.i("PhotoCraftLayers", "no action $action")
                }
            }, 400)
            return
        }
        openThenAct(path, action, 0)
    }

    private fun runCameraProbe(host: String, live: Boolean, guid: String?, capture: Boolean, attempt: Int) {
        Handler(mainLooper).postDelayed({
            val guidParam = if (guid.isNullOrBlank()) "" else ",\"guid\":\"$guid\""
            val opened = nativeExecute("camera.open", "{\"mode\":\"wifi\",\"host\":\"$host\",\"timeoutMs\":15000$guidParam}")
            Log.i("PhotoCraftCamera", "camera.open $host rc=$opened (attempt $attempt)")
            if (opened != 0 && attempt < 6) {
                runCameraProbe(host, live, guid, capture, attempt + 1)
                return@postDelayed
            }
            if (opened != 0) {
                Log.i("PhotoCraftCamera", "camera.open failed after ${attempt + 1} attempts")
                return@postDelayed
            }
            awaitCameraConnection(host, live, capture, 0)
        }, 1500)
    }

    /// A Wi-Fi body takes several seconds to finish PTP/IP setup. Poll the
    /// engine's snapshot instead of assuming the 4-second fixed window used by
    /// the first S33 run; that window expired before the ZV-E10 connected, so
    /// `camera.liveView` was sent to a body that was still pending.
    private fun awaitCameraConnection(host: String, live: Boolean, capture: Boolean, tick: Int) {
        Handler(mainLooper).postDelayed({
            val state = nativeExecuteText("camera.state", "{}")
            Log.i("PhotoCraftCamera", "camera.state#$tick $state")
            val result = try {
                state?.let { JSONObject(it).optJSONObject("result") }
            } catch (_: Exception) {
                null
            }
            val connected = result?.optBoolean("connected") == true
            val pending = result?.optBoolean("pending") == true
            val error = result?.optString("error").orEmpty()
            if (!connected && pending && error.isEmpty() && tick < 24) {
                awaitCameraConnection(host, live, capture, tick + 1)
                return@postDelayed
            }
            if (!connected) {
                Log.i("PhotoCraftCamera", "camera.connect failed ($host): ${error.ifEmpty { "not connected" }}")
                return@postDelayed
            }
            if (live) {
                Log.i("PhotoCraftCamera", "camera.liveView rc=${nativeExecute("camera.liveView", "{\"on\":true}")}")
                Handler(mainLooper).postDelayed({
                    Log.i("PhotoCraftCamera", "liveFrameBytes=${nativeLiveFrameBytes()}")
                }, 2000)
                for (sample in 1..8) {
                    Handler(mainLooper).postDelayed({
                        Log.i("PhotoCraftCamera", "liveFrameBytes#$sample=${nativeLiveFrameBytes()}")
                    }, 2000L + sample * 1500L)
                }
            }
            if (capture) {
                Handler(mainLooper).postDelayed({
                    Log.i("PhotoCraftCamera", "camera.liveView(off) rc=${nativeExecute("camera.liveView", "{\"on\":false}")}")
                    val path = java.io.File(filesDir, "wifi-capture.jpg").absolutePath
                    Log.i("PhotoCraftCamera", "camera.capture ${nativeExecuteText("camera.capture", "{\"path\":\"$path\"}")}")
                    Handler(mainLooper).postDelayed({
                        val file = java.io.File(path)
                        Log.i("PhotoCraftCamera", "capture file=${if (file.exists()) file.length() else -1} bytes")
                        Log.i("PhotoCraftCamera", "camera.state(after capture) ${nativeExecuteText("camera.state", "{}")}")
                    }, 8000)
                }, 9000)
            }
        }, 1000)
    }

    /// The engine session exists only after the SwiftUI surface has created
    /// it, so a launch-time import retries instead of racing the view.
    private fun importWhenReady(path: String, attempt: Int) {
        Handler(mainLooper).postDelayed({
            val result = nativeImportPath(path)
            Log.i("PhotoCraftImport", "import $path -> $result (attempt $attempt)")
            if (result != 0 && attempt < 5) {
                importWhenReady(path, attempt + 1)
                return@postDelayed
            }
            nativeExecute("layer.list", "{\"flat\":true}")
        }, if (attempt == 0) 1200L else 1000L)
    }

    private fun openThenAct(path: String, action: String?, attempt: Int) {
        Handler(mainLooper).postDelayed({
            val opened = nativePickedDocument(path)
            Log.i("PhotoCraftAi", "pcOpenPath $path -> $opened (attempt $attempt)")
            if (opened != 0) {
                if (attempt < 3) openThenAct(path, action, attempt + 1) else return@postDelayed
                return@postDelayed
            }
            if (action == "ai-mask") {
                autoApplySubjectMask = true
                Handler(mainLooper).postDelayed({
                    val job = nativeStartSubject()
                    Log.i("PhotoCraftAi", "subject job $job")
                }, 800)
            } else if (action == "ai-selection") {
                autoApplySubjectSelection = true
                Handler(mainLooper).postDelayed({
                    val job = nativeStartSubject()
                    Log.i("PhotoCraftAi", "selection subject job $job")
                }, 800)
            } else if (action == "snapshot") {
                Handler(mainLooper).postDelayed({ saveMaskEvidence("doc.png") }, 800)
            } else if (action == "layers") {
                // S6-01: drive the layers panel's command set from one place so
                // the device log proves every control works on the real engine.
                Handler(mainLooper).postDelayed({ runLayersScript() }, 800)
            } else if (action == "adjust") {
                Handler(mainLooper).postDelayed({ runAdjustScript() }, 800)
            }
        }, if (attempt == 0) 1500 else 1000)
    }

    /**
     * The same `layer.*` commands the panel sends: add, rename, opacity, blend,
     * lock, arrange, undo, redo, then list. Each reply is logged; the final
     * list shows the properties the panel rows draw.
     */
    private fun runLayersScript() {
        Log.i("PhotoCraftAdjust", "probe base -> ${nativeRenderProbe()}")
        val steps = listOf(
            "layer.list" to "{\"flat\":true}",
            "layer.new.layer" to "{}",
            "layer.renameLayer" to "{\"name\":\"测试层\"}",
            "layer.setProps" to "{\"opacity\":0.4,\"blend\":\"multiply\"}",
            "layer.setProps" to "{\"locked\":true}",
            "layer.arrange.sendBackward" to "{}",
            "edit.undo" to "{}",
            "edit.redo" to "{}",
            "layer.setProps" to "{\"locked\":false}",
            "layer.list" to "{\"flat\":true}"
        )
        for ((command, params) in steps) {
            val result = nativeExecute(command, params)
            Log.i("PhotoCraftLayers", "$command -> $result")
        }
    }

    /**
     * The adjustments sheet's path: create one brightness/contrast adjustment
     * layer and move it three times under one coalesce key, then a single
     * undo. `layer.list` before, after and after undo shows the layer count
     * going 7 → 8 → 7; one state for the drag proves the coalescing.
     */
    private fun runAdjustScript() {
        val steps = listOf(
            "layer.list" to "{\"flat\":true}",
            "layer.newAdjustmentLayer.brightnessContrast" to "{\"brightness\":40,\"coalesce\":\"adj:test\"}",
            "layer.setAdjustment" to "{\"brightness\":60,\"coalesce\":\"adj:test\"}",
            "layer.setAdjustment" to "{\"brightness\":80,\"coalesce\":\"adj:test\"}",
            "layer.list" to "{\"flat\":true}"
        )
        for ((command, params) in steps) {
            val result = nativeExecute(command, params)
            Log.i("PhotoCraftAdjust", "$command -> $result")
        }
        Log.i("PhotoCraftAdjust", "probe during -> ${nativeRenderProbe()}")
        val undone = nativeExecute("edit.undo", "{}")
        Log.i("PhotoCraftAdjust", "edit.undo -> $undone")
        nativeExecute("layer.list", "{\"flat\":true}")
        Log.i("PhotoCraftAdjust", "probe undone -> ${nativeRenderProbe()}")
    }

    /// Product file entry points from SwiftUI (the editor's 打开 / 保存).
    @Suppress("unused")
    /// Open → edit → save → reopen on one canvas. The probe writes into the
    /// app cache because the app cannot write to `/data/local/tmp`, and logs
    /// each step so the emulator run leaves authoritative numbers.
    private fun runCapacityFlow(path: String) {
        Handler(mainLooper).postDelayed({
            val opened = nativePickedDocument(path)
            val editStarted = System.currentTimeMillis()
            nativeExecute("image.adjustments.brightnessContrast", "{\"brightness\":-20}")
            val editMs = System.currentTimeMillis() - editStarted
            val saveStarted = System.currentTimeMillis()
            val savedBytes = nativeCapacitySave()
            val saveMs = System.currentTimeMillis() - saveStarted
            Log.i("PhotoCraftCapacity", "open=$opened edit=${editMs}ms save=$savedBytes bytes in ${saveMs}ms")
            val reopenStarted = System.currentTimeMillis()
            val reopened = nativeCapacityReopen()
            val reopenMs = System.currentTimeMillis() - reopenStarted
            nativeExecute("layer.list", "{\"flat\":true}")
            Log.i("PhotoCraftCapacity", "reopen=$reopened in ${reopenMs}ms")
        }, 2000)
    }

    /// A picked document is either a PhotoCraft bundle or a foreign file to
    /// import, like the desktop's Open dialog. Both go through the provider's
    /// descriptor: no cache copy, no invented path.
    private fun openPicked(uri: Uri, approved: Boolean) {
        try {
            val name = displayName(uri)
            contentResolver.openFileDescriptor(uri, "r")?.use { descriptor ->
                val result = if (name.endsWith(".pcraft", ignoreCase = true)) {
                    nativePickedDocumentFd(descriptor.fd)
                } else if (approved) {
                    nativeImportFdApproved(descriptor.fd)
                } else {
                    nativeImportFd(descriptor.fd)
                }
                Log.i("PhotoCraftPick", "picked $uri ($name) approved=$approved -> $result")
                if (result == 0) {
                    val label = if (name.isBlank()) "文件" else name
                    val message = if (name.endsWith(".pcraft", ignoreCase = true)) {
                        "已打开 $label"
                    } else {
                        "已导入 $label"
                    }
                    Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
                } else if (!name.endsWith(".pcraft", ignoreCase = true)) {
                    askApproval(uri, name)
                }
            } ?: Log.e("PhotoCraftPick", "no descriptor for $uri")
        } catch (error: Exception) {
            Log.e("PhotoCraftPick", "pick failed", error)
            Toast.makeText(this, "无法读取文件", Toast.LENGTH_SHORT).show()
        }
    }

    /// The library shows a photo only when `<path>.thumb.jpg` exists. Rows
    /// written by flows that never went through the picker copy (batch results,
    /// older builds) kept a placeholder forever. Fill the gaps once per launch
    /// on a worker; a failure leaves the row on its placeholder.
    private fun backfillThumbnails() {
        Thread {
            try {
                val index = File(filesDir, "library.json")
                if (!index.exists()) return@Thread
                val photos = org.json.JSONObject(index.readText()).optJSONArray("photos") ?: return@Thread
                for (i in 0 until photos.length()) {
                    val path = photos.optJSONObject(i)?.optString("path").orEmpty()
                    if (path.isEmpty()) continue
                    val file = File(path)
                    if (!file.exists()) continue
                    val thumb = File(path + ".thumb.jpg")
                    if (!thumb.exists() || thumb.length() == 0L) makeThumbnail(file)
                }
            } catch (error: Exception) {
                Log.w("PhotoCraftLibrary", "thumbnail backfill: ${error.message}")
            }
        }.start()
    }

    /** Bounded gallery preview, decoded on the picker-copy worker. */
    private fun makeThumbnail(file: File) {
        try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.absolutePath, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return
            var sample = 1
            while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 1024) sample *= 2
            val bitmap = BitmapFactory.decodeFile(file.absolutePath,
                BitmapFactory.Options().apply { inSampleSize = sample }) ?: return
            val ratio = minOf(1f, 512f / maxOf(bitmap.width, bitmap.height))
            val scaled = Bitmap.createScaledBitmap(bitmap,
                maxOf(1, (bitmap.width * ratio).toInt()), maxOf(1, (bitmap.height * ratio).toInt()), true)
            val orientation = if (Build.VERSION.SDK_INT >= 24) {
                android.media.ExifInterface(file.absolutePath).getAttributeInt(
                    android.media.ExifInterface.TAG_ORIENTATION, 1)
            } else 1
            val matrix = Matrix().apply {
                when (orientation) {
                    2 -> setScale(-1f, 1f)
                    3 -> setRotate(180f)
                    4 -> setScale(1f, -1f)
                    5 -> { setRotate(90f); postScale(-1f, 1f) }
                    6 -> setRotate(90f)
                    7 -> { setRotate(270f); postScale(-1f, 1f) }
                    8 -> setRotate(270f)
                }
            }
            val preview = Bitmap.createBitmap(scaled, 0, 0, scaled.width, scaled.height, matrix, true)
            File(file.absolutePath + ".thumb.jpg").outputStream().use {
                check(preview.compress(Bitmap.CompressFormat.JPEG, 82, it))
            }
            if (preview !== scaled) preview.recycle()
            if (scaled !== bitmap) scaled.recycle()
            bitmap.recycle()
        } catch (error: Exception) {
            Log.w("PhotoCraftLibrary", "Thumbnail unavailable for ${file.name}: ${error.message}")
        }
    }

    private fun displayName(uri: Uri): String {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) return cursor.getString(0) ?: ""
        }
        return uri.lastPathSegment ?: ""
    }

    /// The engine refuses a PSD whose pixel estimate is above the soft limit
    /// until a person approves; the widget names the estimate.
    private fun askApproval(uri: Uri, name: String) {
        val required = nativeImportApprovalRequired()
        if (required <= 0) return
        val gb = String.format(java.util.Locale.US, "%.1f", required / 1_000_000_000.0)
        AlertDialog.Builder(this)
            .setTitle("需要更多内存")
            .setMessage("$name 预计需要约 $gb GB 像素内存。继续可能让系统因内存不足结束应用。")
            .setPositiveButton("仍然打开") { _, _ -> openPicked(uri, approved = true) }
            .setNegativeButton("取消", null)
            .show()
    }

    fun uiRequest(what: String) {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            runOnUiThread { uiRequest(what) }
            return
        }
        if (what.startsWith("{")) {
            localCameraRequest(what)
            return
        }
        when (what) {
            "open" -> pickDocument.launch(arrayOf("*/*"))
            "photo" -> { placePhotoAsLayer = false; launchPhotoPicker() }
            "photo-layer" -> { placePhotoAsLayer = true; launchPhotoPicker() }
            "save" -> saveDocument.launch("studio-out.pcraft")
            "batch-select" -> { importingToLibrary = false; pickBatchPhotos.launch(arrayOf("image/*")) }
            "library-select" -> { importingToLibrary = true; pickBatchPhotos.launch(arrayOf("image/*")) }
            else -> Log.i("PhotoCraftUI", "unknown request $what")
        }
    }

    /// Commands for the device camera arrive as JSON because the shared page
    /// hands over coordinates and values, not just a verb.
    private fun localCameraRequest(what: String) {
        val request = try {
            org.json.JSONObject(what)
        } catch (error: Exception) {
            Log.e("PhotoCraftLocalCamera", "bad request $what", error)
            return
        }
        when (request.optString("op")) {
            "start" -> {
                if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) ==
                    PackageManager.PERMISSION_GRANTED
                ) {
                    localCamera.start()
                } else {
                    localCamera.markPermissionNeeded()
                    requestCameraPermission.launch(Manifest.permission.CAMERA)
                }
            }
            "stop" -> localCamera.stop()
            "lens" -> localCamera.switchLens()
            "flash" -> localCamera.cycleFlash()
            "ev" -> localCamera.setEV(request.optDouble("value", 0.0))
            "focus" -> localCamera.focus(
                request.optDouble("x", 0.5).toFloat(),
                request.optDouble("y", 0.5).toFloat()
            )
            "capture" -> localCamera.capture()
            else -> Log.i("PhotoCraftLocalCamera", "unknown op $what")
        }
    }

    private fun launchPhotoPicker() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pickPhotoModern.launch(
                PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
            )
        } else {
            pickPhotoLegacy.launch("image/*")
        }
    }

    private fun pickedPhoto(uri: Uri?) {
        if (uri == null) return
        Log.i("PhotoCraftPhoto", "selected $uri (${displayName(uri)})")
        if (placePhotoAsLayer) {
            placePhotoAsLayer = false
            placePickedPhoto(uri)
            return
        }
        openPicked(uri, approved = false)
    }

    /// The camera page's album import: copy the provider bytes to the app
    /// cache, because `file.placeEmbedded` takes a path, then let the engine
    /// place the file as a layer in the open project.
    private fun placePickedPhoto(uri: Uri) {
        val name = displayName(uri).ifBlank { "album.jpg" }
        val ext = name.substringAfterLast('.', "jpg").take(8)
        val target = File(cacheDir, "album-${System.currentTimeMillis()}.$ext")
        try {
            contentResolver.openInputStream(uri)?.use { input ->
                target.outputStream().use { output -> input.copyTo(output) }
            } ?: throw IllegalStateException("no stream for $uri")
            val ok = nativePlaceEmbedded(target.absolutePath)
            val message = if (ok) "已导入到画布 · $name" else "相册导入失败"
            Log.i("PhotoCraftPhoto", "place $target -> $ok")
            Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
        } catch (error: Exception) {
            Log.e("PhotoCraftPhoto", "place failed", error)
            Toast.makeText(this, "无法读取照片", Toast.LENGTH_SHORT).show()
        }
    }

    /// Publishes a JPEG the engine rendered into the system photo library.
    /// API 29+ uses a pending MediaStore row so a half-written file is never
    /// visible; older releases fall back to the legacy insert.
    @Suppress("unused")
    fun publishImage(path: String): Boolean {
        val file = File(path)
        if (!file.exists() || file.length() == 0L) {
            Log.e("PhotoCraftExport", "missing export file $path")
            return false
        }
        return try {
            val uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, file.name)
                    put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                    put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/PhotoCraft")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val target = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                    ?: return false
                contentResolver.openOutputStream(target)?.use { output ->
                    file.inputStream().use { input -> input.copyTo(output) }
                } ?: return false
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                contentResolver.update(target, values, null, null)
                target
            } else {
                @Suppress("DEPRECATION")
                MediaStore.Images.Media.insertImage(contentResolver, file.absolutePath, file.name, null)
                    ?.let(Uri::parse)
            }
            if (uri == null) false else {
                Log.i("PhotoCraftExport", "published $uri")
                Toast.makeText(this, "已导出到相册", Toast.LENGTH_SHORT).show()
                true
            }
        } catch (error: Exception) {
            Log.e("PhotoCraftExport", "publish failed", error)
            false
        }
    }

    /// Called from the shared SwiftUI Text panel through `pc_ime_log`, so the
    /// composition and commit trail lands in logcat.
    @Suppress("unused")
    fun logIme(line: String) {
        Log.i("PhotoCraftText", line)
    }

    /// Called from `pc_ai_bridge_run` (JNI) after the SwiftUI panel starts a
    /// platform job. ML Kit completes on the main thread, the thread that owns
    /// the Rust job store, so the result can go straight back through JNI.
    @Suppress("unused")
    fun runAiJob(job: Long, kind: String) {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            runOnUiThread { runAiJob(job, kind) }
            return
        }
        val info = nativeAiSnapshotInfo()
        if (info == 0L) {
            nativeAiFail(job, "no engine snapshot")
            return
        }
        val width = (info ushr 32).toInt()
        val height = (info and 0xffffffffL).toInt()
        if (width <= 0 || height <= 0) {
            nativeAiFail(job, "snapshot size ${width}x${height}")
            return
        }
        val bytes = ByteArray(width * height * 4)
        val written = nativeAiSnapshotInto(0L, bytes)
        if (written != bytes.size) {
            nativeAiFail(job, "snapshot read $written/${bytes.size} bytes")
            return
        }
        // RGBA8 from the engine; ARGB_8888 stores bytes in the same RGBA order.
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(bytes))
        val image = InputImage.fromBitmap(bitmap, 0)
        when (kind) {
            "face" -> faceDetector.process(image)
                .addOnSuccessListener { faces ->
                    nativeAiComplete(job, encodeFaces(faces, width, height))
                }
                .addOnFailureListener { error ->
                    nativeAiFail(job, error.message ?: "ML Kit face detection failed")
                }
            "pose", "torso" -> poseDetector.process(image)
                .addOnSuccessListener { pose ->
                    nativeAiComplete(job, encodePose(pose, kind, width, height))
                }
                .addOnFailureListener { error ->
                    nativeAiFail(job, error.message ?: "ML Kit pose detection failed")
                }
            "subject" -> subjectSegmenter.process(image)
                .addOnSuccessListener { mask -> completeSubjectMask(job, mask) }
                .addOnFailureListener { error ->
                    nativeAiFail(job, error.message ?: "ML Kit selfie segmentation failed")
                }
            else -> nativeAiFail(job, "unknown AI job: $kind")
        }
    }

    private fun encodeFaces(faces: List<Face>, width: Int, height: Int): String {
        val regions = JSONArray()
        faces.take(8).forEach { face ->
            val box = face.boundingBox
            regions.put(region("face", box.left.toFloat(), box.top.toFloat(),
                box.right.toFloat(), box.bottom.toFloat(), 1.0f, width, height))
        }
        return JSONObject().put("regions", regions).toString()
    }

    private fun encodePose(pose: Pose, kind: String, width: Int, height: Int): String {
        val regions = JSONArray()
        val points = JSONArray()
        if (kind == "torso") {
            val names = listOf(
                PoseLandmark.LEFT_SHOULDER, PoseLandmark.RIGHT_SHOULDER,
                PoseLandmark.LEFT_HIP, PoseLandmark.RIGHT_HIP
            )
            val found = names.mapNotNull { pose.getPoseLandmark(it) }
                .filter { it.inFrameLikelihood > 0.25f }
            if (found.size >= 2) {
                regions.put(bounds("torso", found.map { it.position.x }, found.map { it.position.y },
                    found.map { it.inFrameLikelihood }.average().toFloat(), width, height))
            }
        } else {
            val all = pose.allPoseLandmarks.filter { it.inFrameLikelihood > 0.25f }
            if (all.isNotEmpty()) {
                regions.put(bounds("person", all.map { it.position.x }, all.map { it.position.y },
                    all.map { it.inFrameLikelihood }.average().toFloat(), width, height))
            }
            for ((type, label) in poseJointNames) {
                val joint = pose.getPoseLandmark(type) ?: continue
                if (joint.inFrameLikelihood > 0.25f) {
                    points.put(point(label, joint.position.x, joint.position.y,
                        joint.inFrameLikelihood, width, height))
                }
            }
            midpoint(pose, PoseLandmark.LEFT_SHOULDER, PoseLandmark.RIGHT_SHOULDER,
                "neck", width, height)?.let { points.put(it) }
            midpoint(pose, PoseLandmark.LEFT_HIP, PoseLandmark.RIGHT_HIP,
                "root", width, height)?.let { points.put(it) }
        }
        return JSONObject().put("regions", regions).put("points", points).toString()
    }

    /// Stable joint labels shared with the iOS Vision backend. ML Kit has no
    /// neck/root landmark, so those two are derived midpoints below.
    private val poseJointNames = listOf(
        PoseLandmark.NOSE to "nose",
        PoseLandmark.LEFT_SHOULDER to "left_shoulder",
        PoseLandmark.RIGHT_SHOULDER to "right_shoulder",
        PoseLandmark.LEFT_ELBOW to "left_elbow",
        PoseLandmark.RIGHT_ELBOW to "right_elbow",
        PoseLandmark.LEFT_WRIST to "left_wrist",
        PoseLandmark.RIGHT_WRIST to "right_wrist",
        PoseLandmark.LEFT_HIP to "left_hip",
        PoseLandmark.RIGHT_HIP to "right_hip",
        PoseLandmark.LEFT_KNEE to "left_knee",
        PoseLandmark.RIGHT_KNEE to "right_knee",
        PoseLandmark.LEFT_ANKLE to "left_ankle",
        PoseLandmark.RIGHT_ANKLE to "right_ankle",
    )

    private fun midpoint(pose: Pose, a: Int, b: Int, label: String,
                         width: Int, height: Int): JSONObject? {
        val first = pose.getPoseLandmark(a) ?: return null
        val second = pose.getPoseLandmark(b) ?: return null
        if (first.inFrameLikelihood <= 0.25f || second.inFrameLikelihood <= 0.25f) return null
        return point(
            label,
            (first.position.x + second.position.x) / 2f,
            (first.position.y + second.position.y) / 2f,
            minOf(first.inFrameLikelihood, second.inFrameLikelihood),
            width,
            height,
        )
    }

    /// Converts ML Kit's confidence buffer to GRAY8 (0 = hide, 255 = reveal),
    /// hands it to the engine, and applies it to the active layer. The mask
    /// never enters UI state; the compositor draws the cutout.
    private fun completeSubjectMask(job: Long, mask: SegmentationMask) {
        val width = mask.width
        val height = mask.height
        val floats = mask.buffer?.asFloatBuffer()
        if (floats == null || width <= 0 || height <= 0) {
            nativeAiFail(job, "segmentation mask ${width}x$height")
            return
        }
        val gray = ByteArray(width * height)
        var foreground = 0
        val bins = IntArray(5)
        for (index in gray.indices) {
            val confidence = floats.get(index).coerceIn(0f, 1f)
            val value = (confidence * 255f).toInt()
            gray[index] = value.toByte()
            if (value >= 128) foreground++
            when {
                confidence >= 0.9f -> bins[0]++
                confidence >= 0.7f -> bins[1]++
                confidence >= 0.5f -> bins[2]++
                confidence >= 0.3f -> bins[3]++
                confidence >= 0.1f -> bins[4]++
            }
        }
        Log.i("PhotoCraftAi", "subject mask ${width}x$height foreground=${100 * foreground / gray.size}% bins(>=.9,.7,.5,.3,.1)=${bins.joinToString()}")
        nativeAiCompleteMask(job, width, height, gray)
        if (autoApplySubjectMask) {
            autoApplySubjectMask = false
            val applied = nativeAiApplyMask(job)
            Log.i("PhotoCraftAi", "subject mask applied -> $applied")
            Handler(mainLooper).postDelayed({ saveMaskEvidence("ai_mask.png") }, 700)
        }
        if (autoApplySubjectSelection) {
            autoApplySubjectSelection = false
            Handler(mainLooper).postDelayed({
                saveMaskEvidence("ai_selection_before.png")
                val applied = nativeAiApplySelection(job)
                Log.i("PhotoCraftAi", "subject selection applied -> $applied")
                val adjusted = nativeExecute(
                    "image.adjustments.brightnessContrast",
                    "{\"brightness\":40,\"contrast\":0}"
                )
                Log.i("PhotoCraftAi", "selection brightness -> $adjusted")
                Handler(mainLooper).postDelayed({ saveMaskEvidence("ai_selection_after.png") }, 700)
            }, 400)
        }
    }

    /// Writes the masked composite and logs its alpha, so the run proves the
    /// pixels reached the canvas, not just the job store.
    private fun saveMaskEvidence(name: String) {
        val info = nativeAiSnapshotInfo()
        if (info == 0L) {
            Log.e("PhotoCraftAi", "mask snapshot unavailable")
            return
        }
        val width = (info ushr 32).toInt()
        val height = (info and 0xffffffffL).toInt()
        val bytes = ByteArray(width * height * 4)
        val written = nativeAiSnapshotInto(0L, bytes)
        if (written != bytes.size) {
            Log.e("PhotoCraftAi", "mask snapshot read $written/${bytes.size}")
            return
        }
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(bytes))
        val file = java.io.File(filesDir, name)
        java.io.FileOutputStream(file).use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        var transparent = 0
        for (index in 3 until bytes.size step 4) if ((bytes[index].toInt() and 0xff) == 0) transparent++
        Log.i("PhotoCraftAi", "mask snapshot ${width}x$height transparent=${100 * transparent / (width * height)}% -> ${file.absolutePath}")
    }

    private fun bounds(label: String, xs: List<Float>, ys: List<Float>, confidence: Float,
                       width: Int, height: Int): JSONObject =
        region(label, xs.min(), ys.min(), xs.max(), ys.max(), confidence, width, height)

    private fun region(label: String, left: Float, top: Float, right: Float, bottom: Float,
                       confidence: Float, width: Int, height: Int): JSONObject =
        JSONObject()
            .put("label", label)
            .put("x", left.toDouble() / width)
            .put("y", top.toDouble() / height)
            .put("width", (right - left).toDouble() / width)
            .put("height", (bottom - top).toDouble() / height)
            .put("confidence", confidence.toDouble())

    private fun point(label: String, x: Float, y: Float, confidence: Float,
                      width: Int, height: Int): JSONObject =
        JSONObject()
            .put("label", label)
            .put("person", 0)
            .put("x", x.toDouble() / width)
            .put("y", y.toDouble() / height)
            .put("confidence", confidence.toDouble())

    override fun onDestroy() {
        host.close()
        super.onDestroy()
    }

    private external fun nativeCreate(root: String, editor: Boolean): Long
    private external fun nativeNavigateBack(): Boolean
    private external fun nativeAiBridgeInit()
    private external fun nativeAiSnapshotInfo(): Long
    private external fun nativeAiSnapshotInto(handle: Long, out: ByteArray): Int
    private external fun nativeAiComplete(job: Long, json: String)
    private external fun nativeAiCompleteMask(job: Long, width: Int, height: Int, gray: ByteArray)
    private external fun nativeAiApplyMask(job: Long): Int
    private external fun nativeAiApplySelection(job: Long): Int
    private external fun nativeStartSubject(): Long
    private external fun nativeAiFail(job: Long, message: String)
    private external fun nativeBatchPicked(payload: String)
    private external fun nativePickedDocument(path: String): Int
    private external fun nativeImportPath(path: String): Int
    private external fun nativePlaceEmbedded(path: String): Boolean
    private external fun nativeExecute(command: String, params: String): Int
    private external fun nativeExecuteText(command: String, params: String): String?
    private external fun nativeLiveFrameBytes(): Int
    private external fun nativeRenderProbe(): String?
    private external fun nativePickedDocumentFd(fd: Int): Int
    private external fun nativeImportFd(fd: Int): Int
    private external fun nativeImportFdApproved(fd: Int): Int
    private external fun nativeSavePcraftFd(fd: Int): Int
    private external fun nativeImportApprovalRequired(): Long
    private external fun nativeCapacitySave(): Long
    private external fun nativeCapacityReopen(): Int
    private external fun nativeCrashRust()
    private external fun nativeCrashSwift()
    private external fun nativePanicRust(): Int

    companion object {
        init {
            System.loadLibrary("PhotoCraftMobile")
        }
    }
}
