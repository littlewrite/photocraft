package dev.photocraft.mobile

import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Matrix
import android.util.Log
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.ImageProxy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.MeteringPointFactory
import androidx.camera.core.DisplayOrientedMeteringPointFactory
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import org.json.JSONObject
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.math.roundToInt

/**
 * The phone's own camera for the shared capture page. CameraX owns the session;
 * this class turns analysis frames into JPEG files in a mailbox folder and
 * publishes its state there, because the SwiftUI layer reaches the platform
 * only through `uiRequest` strings. The mailbox lives under the app's files
 * directory, which the shared layer also knows (`MobileLibrary.root`).
 */
class LocalCamera(private val activity: LifecycleOwner) {
    private val context: Context = (activity as Context)
    private val dir = File(context.filesDir, "LocalCamera").apply { mkdirs() }
    private val captureDir = File(context.filesDir, "Captures").apply { mkdirs() }
    private val analysisExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val lock = Any()

    private var provider: ProcessCameraProvider? = null
    private var camera: Camera? = null
    private var imageCapture: ImageCapture? = null
    private var imageAnalysis: ImageAnalysis? = null
    private var started = false
    private var back = true
    private var flash = "off"
    private var ev = 0.0
    private var shots = 0
    private var lastFile = ""
    private var lastBytes = 0
    private var error = ""
    private var frameSeq = 0
    private var lastFrameAt = 0L

    fun start() {
        if (started) return
        if (ContextCompat.checkSelfPermission(context, android.Manifest.permission.CAMERA) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            error = "需要相机权限"
            publish()
            return
        }
        started = true
        error = ""
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            try {
                val bound = future.get()
                provider = bound
                bind(bound)
            } catch (failure: Exception) {
                started = false
                error = "相机启动失败"
                publish()
            }
        }, ContextCompat.getMainExecutor(context))
    }

    /** Called after the user grants the camera permission. */
    fun startAfterPermission() {
        error = ""
        started = false
        start()
    }

    fun markPermissionNeeded() {
        error = "需要相机权限"
        publish()
    }

    fun startAfterPermissionDenied() {
        error = "相机权限被拒绝"
        publish()
    }

    fun stop() {
        started = false
        provider?.unbindAll()
        camera = null
        imageCapture = null
        imageAnalysis = null
        publish()
    }

    fun switchLens() {
        back = !back
        flash = "off"
        provider?.let { bind(it) }
    }

    fun cycleFlash() {
        if (!back) {
            flash = "off"
            publish()
            return
        }
        flash = when (flash) {
            "off" -> "auto"
            "auto" -> "on"
            else -> "off"
        }
        imageCapture?.flashMode = when (flash) {
            "on" -> ImageCapture.FLASH_MODE_ON
            "auto" -> ImageCapture.FLASH_MODE_AUTO
            else -> ImageCapture.FLASH_MODE_OFF
        }
        publish()
    }

    fun setEV(value: Double) {
        ev = value.coerceIn(-3.0, 3.0)
        val state = camera?.cameraInfo?.exposureState ?: run {
            publish()
            return
        }
        val step = state.exposureCompensationStep.toFloat().takeIf { it > 0f } ?: (1f / 3f)
        val range = state.exposureCompensationRange
        val index = (ev / step).roundToInt().coerceIn(range.lower, range.upper)
        camera?.cameraControl?.setExposureCompensationIndex(index)
        publish()
    }

    fun focus(x: Float, y: Float) {
        val current = camera ?: return
        val window = (activity as? android.app.Activity)?.windowManager ?: return
        @Suppress("DEPRECATION")
        val display = window.defaultDisplay
        val factory: MeteringPointFactory = DisplayOrientedMeteringPointFactory(display, current.cameraInfo, 1000f, 1000f)
        val point = factory.createPoint(x * 1000f, y * 1000f)
        val action = FocusMeteringAction.Builder(point, FocusMeteringAction.FLAG_AF or FocusMeteringAction.FLAG_AE)
            .setAutoCancelDuration(3, TimeUnit.SECONDS)
            .build()
        current.cameraControl.startFocusAndMetering(action)
    }

    fun capture() {
        val capture = imageCapture ?: return
        val file = File(captureDir, "local-${System.currentTimeMillis()}.jpg")
        val options = ImageCapture.OutputFileOptions.Builder(file).build()
        capture.takePicture(options, analysisExecutor, object : ImageCapture.OnImageSavedCallback {
            override fun onImageSaved(output: ImageCapture.OutputFileResults) {
                shots += 1
                lastFile = file.absolutePath
                lastBytes = file.length().toInt()
                error = ""
                publish()
            }

            override fun onError(exception: ImageCaptureException) {
                Log.e("LocalCamera", "capture failed code=${exception.imageCaptureError}", exception)
                error = "保存照片失败"
                publish()
            }
        })
    }

    private fun bind(bound: ProcessCameraProvider) {
        bound.unbindAll()
        var selector = if (back) CameraSelector.DEFAULT_BACK_CAMERA else CameraSelector.DEFAULT_FRONT_CAMERA
        if (!bound.hasCamera(selector)) {
            back = !back
            selector = if (back) CameraSelector.DEFAULT_BACK_CAMERA else CameraSelector.DEFAULT_FRONT_CAMERA
        }
        if (!bound.hasCamera(selector)) {
            started = false
            error = "没有找到相机"
            publish()
            return
        }
        val resolution = ResolutionSelector.Builder()
            .setResolutionStrategy(
                ResolutionStrategy(
                    android.util.Size(640, 480),
                    ResolutionStrategy.FALLBACK_RULE_CLOSEST_LOWER_THEN_HIGHER
                )
            )
            .build()
        val analysis = ImageAnalysis.Builder()
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888)
            .setResolutionSelector(resolution)
            .build()
        analysis.setAnalyzer(analysisExecutor) { proxy -> analyze(proxy) }
        val capture = ImageCapture.Builder()
            .setCaptureMode(ImageCapture.CAPTURE_MODE_MINIMIZE_LATENCY)
            .build()
        capture.flashMode = when (flash) {
            "on" -> ImageCapture.FLASH_MODE_ON
            "auto" -> ImageCapture.FLASH_MODE_AUTO
            else -> ImageCapture.FLASH_MODE_OFF
        }
        try {
            val boundCamera = bound.bindToLifecycle(activity, selector, analysis, capture)
            camera = boundCamera
            imageAnalysis = analysis
            imageCapture = capture
            if (!boundCamera.cameraInfo.hasFlashUnit()) {
                flash = "off"
                capture.flashMode = ImageCapture.FLASH_MODE_OFF
            }
            error = ""
            // Reapply bias: a fresh camera starts at its default index.
            setEV(ev)
            publish()
        } catch (failure: Exception) {
            started = false
            error = "相机启动失败"
            publish()
        }
    }

    private fun analyze(proxy: ImageProxy) {
        try {
            val now = System.currentTimeMillis()
            if (now - lastFrameAt < 120) return
            lastFrameAt = now
            val bitmap = proxy.toBitmap()
            val rotation = proxy.imageInfo.rotationDegrees
            val rotated = if (rotation == 0) bitmap else Bitmap.createBitmap(
                bitmap, 0, 0, bitmap.width, bitmap.height,
                Matrix().apply { postRotate(rotation.toFloat()) }, true
            )
            val scaled = if (rotated.width > 640) {
                val height = (rotated.height * 640f / rotated.width).roundToInt().coerceAtLeast(1)
                Bitmap.createScaledBitmap(rotated, 640, height, true)
            } else {
                rotated
            }
            val seq = frameSeq + 1
            val name = "live-${seq % 2}.jpg"
            val target = File(dir, name)
            val temp = File(dir, "$name.tmp")
            temp.outputStream().use { out ->
                scaled.compress(Bitmap.CompressFormat.JPEG, 70, out)
            }
            if (temp.renameTo(target)) {
                synchronized(lock) {
                    frameSeq = seq
                    publishLocked(name)
                }
            }
        } catch (failure: Exception) {
            error = "取景失败"
        } finally {
            proxy.close()
        }
    }

    private fun publish() {
        synchronized(lock) { publishLocked(if (frameSeq % 2 == 0) "live-1.jpg" else "live-0.jpg") }
    }

    private fun publishLocked(frameName: String) {
        val root = JSONObject()
            .put("available", started)
            .put("running", camera != null)
            .put("error", error)
            .put("lens", if (back) "后置" else "前置")
            .put("flash", when (flash) {
                "on" -> "开"
                "auto" -> "自动"
                else -> "关"
            })
            .put("ev", ev)
            .put("shots", shots)
            .put("file", lastFile)
            .put("name", if (lastFile.isEmpty()) "" else File(lastFile).name)
            .put("bytes", lastBytes)
            .put("frame", frameSeq)
            .put("framePath", frameName)
        val temp = File(dir, "state.json.tmp")
        try {
            temp.writeText(root.toString())
            temp.renameTo(File(dir, "state.json"))
        } catch (failure: Exception) {
            // The previous state stays readable; the next publish retries.
        }
    }
}
