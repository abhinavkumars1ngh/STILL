package app.still.still

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.SurfaceTexture
import android.hardware.camera2.CameraAccessException
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureFailure
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.CaptureResult
import android.hardware.camera2.DngCreator
import android.hardware.camera2.TotalCaptureResult
import android.hardware.camera2.params.ColorSpaceTransform
import android.hardware.camera2.params.MeteringRectangle
import android.hardware.camera2.params.OutputConfiguration
import android.hardware.camera2.params.RggbChannelVector
import android.hardware.camera2.params.SessionConfiguration
import android.media.Image
import android.media.ImageReader
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.StatFs
import android.util.Log
import android.util.Rational
import android.util.Size
import android.view.Surface
import androidx.exifinterface.media.ExifInterface
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.Date
import java.util.Locale
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt

/**
 * Manages a single Camera2 device + capture session + GL preview + YUV analysis + still JPEG/RAW capture.
 * All Camera2, analysis, and still I/O run on dedicated HandlerThreads (never the main thread).
 */
class Camera2Session(
    private val ctx: Context,
    val cam: CamInfo,
    private val outputTexture: SurfaceTexture,
    private val quality: String,
    private val highRes: Boolean,
    private val lut: LutState,
    private val sensors: DeviceSensors,
    private val emit: (Map<String, Any?>) -> Unit,
) {
    private val camThread = HandlerThread("still-cam2").also { it.start() }
    private val camHandler = Handler(camThread.looper)
    private val camExecutor = Executor { r -> camHandler.post(r) }

    private val analysisThread = HandlerThread("still-analysis").also { it.start() }
    private val analysisHandler = Handler(analysisThread.looper)

    private val captureThread = HandlerThread("still-capture").also { it.start() }
    private val captureHandler = Handler(captureThread.looper)

    private var renderer: GlPreviewRenderer? = null
    private var previewSurface: Surface? = null
    private var analysisReader: ImageReader? = null
    private var jpegReader: ImageReader? = null
    private var rawReader: ImageReader? = null
    private var rawSessionSupported = false
    private var highResActive = false
    private var activeJpegSize: Size? = null
    @Volatile private var lastActivePhysicalId: String? = null

    @Volatile private var cameraDevice: CameraDevice? = null
    @Volatile private var captureSession: CameraCaptureSession? = null
    private val closed = AtomicBoolean(false)

    // Preview dimensions (upright portrait)
    var outWidth: Int = 0
        private set
    var outHeight: Int = 0
        private set

    // Control state (guarded by lock)
    private val stateLock = Any()
    private var exposureMode = "auto"
    private var iso: Int = (cam.isoRange?.lower ?: 100).coerceAtLeast(100)
    private var exposureNs: Long = 10_000_000L.coerceIn(
        cam.exposureRange?.lower ?: 1_000_000L,
        cam.exposureRange?.upper ?: 100_000_000L,
    )
    private var exposureBias: Double = 0.0
    private var focusMode = "auto"
    private var focusDistance: Double = 1.0 // 0 = closest, 1 = infinity
    private var wbMode = "auto"
    private var kelvin: Double = 5500.0
    private var tint: Double = 0.0
    private var zoom: Double = 1.0.coerceIn(cam.zoomMin, cam.zoomMax)
    private var aeAfLocked = false
    private var torchEnabled = false
    private var videoStabilization = "standard"
    private var afRegions: Array<MeteringRectangle>? = null
    private var aeRegions: Array<MeteringRectangle>? = null

    // Live telemetry cache
    @Volatile private var lastAutoTransform: ColorSpaceTransform? = null
    @Volatile private var lastExposureEmitMs = 0L
    @Volatile private var lastFocusState: String? = null
    @Volatile private var lastAnalysisEmitMs = 0L

    // Pending still capture state
    private val captureLock = Any()
    private var pendingCapture: PendingCapture? = null

    private class PendingCapture(
        val dir: String,
        val wantRaw: Boolean,
        val rawFallbackReason: String?,
        val mirrorFront: Boolean,
        val jpegOrientation: Int,
        val latch: CountDownLatch = CountDownLatch(1),
    ) {
        @Volatile var jpegBytes: ByteArray? = null
        @Volatile var rawImage: Image? = null
        @Volatile var totalResult: TotalCaptureResult? = null
        @Volatile var error: CamError? = null
        @Volatile var done = false

        fun isReady(): Boolean = error != null || (
            jpegBytes != null && totalResult != null && (!wantRaw || rawImage != null)
        )
    }

    @SuppressLint("MissingPermission")
    fun start(): Size {
        val camSize = pickPreviewSize()
        val swap = cam.sensorOrientation % 180 == 90
        outWidth = if (swap) camSize.height else camSize.width
        outHeight = if (swap) camSize.width else camSize.height

        val gl = GlPreviewRenderer(
            output = outputTexture,
            outWidth = outWidth,
            outHeight = outHeight,
            camWidth = camSize.width,
            camHeight = camSize.height,
            sensorOrientation = cam.sensorOrientation,
            mirror = cam.isFront,
            lut = lut,
        )
        renderer = gl
        previewSurface = gl.start()

        // Analysis YUV stream
        val yuvSize = pickAnalysisSize(camSize)
        analysisReader = ImageReader.newInstance(yuvSize.width, yuvSize.height, ImageFormat.YUV_420_888, 2).apply {
            setOnImageAvailableListener({ r -> onAnalysisImage(r) }, analysisHandler)
        }

        // Still JPEG stream: use API 31+ max-resolution (e.g. 64MP) only when requested & supported,
        // otherwise use the standard native JPEG resolution for fast, low-memory capture.
        val wantUltraHighRes = highRes && cam.supportsHighResCapture && cam.maxUltraHighResJpeg != null
        val jpegSize = when {
            wantUltraHighRes -> cam.maxUltraHighResJpeg!!
            highRes && cam.maxJpeg != null -> cam.maxJpeg
            else -> cam.maxStandardJpeg ?: cam.maxJpeg ?: camSize
        }
        activeJpegSize = jpegSize
        highResActive = wantUltraHighRes
        jpegReader = ImageReader.newInstance(jpegSize.width, jpegSize.height, ImageFormat.JPEG, 2).apply {
            setOnImageAvailableListener({ r -> onJpegImage(r) }, captureHandler)
        }

        // Optional RAW_SENSOR stream
        if (cam.raw && cam.maxRaw != null) {
            rawReader = ImageReader.newInstance(cam.maxRaw.width, cam.maxRaw.height, ImageFormat.RAW_SENSOR, 2).apply {
                setOnImageAvailableListener({ r -> onRawImage(r) }, captureHandler)
            }
        }

        // Open CameraDevice
        val mgr = ctx.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val openLatch = CountDownLatch(1)
        var openErr: CamError? = null
        try {
            mgr.openCamera(cam.openId, object : CameraDevice.StateCallback() {
                override fun onOpened(camera: CameraDevice) {
                    if (closed.get()) {
                        camera.close()
                        openLatch.countDown()
                        return
                    }
                    cameraDevice = camera
                    openLatch.countDown()
                }

                override fun onDisconnected(camera: CameraDevice) {
                    camera.close()
                    cameraDevice = null
                    if (openLatch.count > 0) {
                        openErr = CamError("no_camera", "Camera disconnected during open")
                        openLatch.countDown()
                    } else if (!closed.get()) {
                        emit(mapOf("type" to "state", "state" to "interrupted"))
                    }
                }

                override fun onError(camera: CameraDevice, error: Int) {
                    camera.close()
                    cameraDevice = null
                    val msg = "CameraDevice error $error"
                    if (openLatch.count > 0) {
                        openErr = CamError("no_camera", msg)
                        openLatch.countDown()
                    } else if (!closed.get()) {
                        emit(mapOf("type" to "state", "state" to "error", "message" to msg))
                    }
                }
            }, camHandler)
        } catch (e: SecurityException) {
            stop()
            throw CamError("permission_denied", e.message ?: "Camera permission denied")
        } catch (e: CameraAccessException) {
            stop()
            throw CamError("no_camera", e.message ?: "Camera access failed")
        }

        if (!openLatch.await(5, TimeUnit.SECONDS)) {
            stop()
            throw CamError("no_camera", "Timed out opening camera ${cam.id}")
        }
        openErr?.let {
            stop()
            throw it
        }
        val dev = cameraDevice ?: run {
            stop()
            throw CamError("no_camera", "Camera ${cam.id} unavailable")
        }

        // Create CaptureSession with graceful 4-step hardware cascade:
        // 1. Preview + YUV Analysis + Chosen JPEG + RAW (if supported)
        // 2. Preview + YUV Analysis + Chosen JPEG
        // 3. Preview + Chosen JPEG (drops YUV analysis when physical sub-camera HAL rejects 3 streams!)
        // 4. Preview + Standard Native JPEG (honest fallback if high-res JPEG rejected with preview)
        val withRaw = rawReader != null
        var sessionOk = createSession(dev, includeRaw = withRaw, includeAnalysis = true) ||
            (withRaw && run {
                rawReader?.close()
                rawReader = null
                createSession(dev, includeRaw = false, includeAnalysis = true)
            })

        if (!sessionOk) {
            analysisReader?.close()
            analysisReader = null
            sessionOk = createSession(dev, includeRaw = false, includeAnalysis = false)
            if (sessionOk) {
                Log.i(TAG, "Configured ${cam.id} without YUV analysis stream (physical/high-res stream limit)")
            }
        }

        if (!sessionOk) {
            val fallback = cam.maxStandardJpeg
            if (fallback != null && fallback != jpegSize) {
                jpegReader?.close()
                jpegReader = ImageReader.newInstance(fallback.width, fallback.height, ImageFormat.JPEG, 2).apply {
                    setOnImageAvailableListener({ r -> onJpegImage(r) }, captureHandler)
                }
                activeJpegSize = fallback
                highResActive = false
                sessionOk = createSession(dev, includeRaw = false, includeAnalysis = false)
                if (sessionOk) {
                    emit(
                        mapOf(
                            "type" to "notice",
                            "message" to "High-resolution stream unavailable with preview; using ${fallback.width}×${fallback.height} native JPEG",
                        ),
                    )
                }
            }
        }
        if (!sessionOk) {
            stop()
            throw CamError("unsupported", "Failed to configure camera capture session for ${cam.id}")
        }
        rawSessionSupported = rawReader != null

        updateRepeatingPreview()
        emit(mapOf("type" to "state", "state" to "running"))
        return Size(outWidth, outHeight)
    }

    private fun createSession(dev: CameraDevice, includeRaw: Boolean, includeAnalysis: Boolean): Boolean {
        val surfaces = mutableListOf<Surface>()
        previewSurface?.let { surfaces.add(it) }
        if (includeAnalysis) analysisReader?.surface?.let { surfaces.add(it) }
        jpegReader?.surface?.let { surfaces.add(it) }
        if (includeRaw) rawReader?.surface?.let { surfaces.add(it) }

        val configs = surfaces.map { s ->
            OutputConfiguration(s).apply {
                cam.physicalId?.let { setPhysicalCameraId(it) }
            }
        }
        val latch = CountDownLatch(1)
        var ok = false
        val cb = object : CameraCaptureSession.StateCallback() {
            override fun onConfigured(session: CameraCaptureSession) {
                if (closed.get()) {
                    session.close()
                } else {
                    captureSession = session
                    ok = true
                }
                latch.countDown()
            }

            override fun onConfigureFailed(session: CameraCaptureSession) {
                Log.w(TAG, "CaptureSession configure failed (id=${cam.id}, raw=$includeRaw, analysis=$includeAnalysis)")
                latch.countDown()
            }
        }
        try {
            val sc = SessionConfiguration(SessionConfiguration.SESSION_REGULAR, configs, camExecutor, cb)
            if (Build.VERSION.SDK_INT >= 29 && !dev.isSessionConfigurationSupported(sc)) {
                Log.w(TAG, "isSessionConfigurationSupported=false (id=${cam.id}, raw=$includeRaw, analysis=$includeAnalysis)")
                return false
            }
            dev.createCaptureSession(sc)
        } catch (e: Exception) {
            Log.w(TAG, "createCaptureSession threw (id=${cam.id}, raw=$includeRaw, analysis=$includeAnalysis)", e)
            return false
        }
        latch.await(5, TimeUnit.SECONDS)
        return ok
    }

    fun notifyLutChanged() {
        renderer?.setLutDirty()
    }

    fun stop() {
        if (!closed.compareAndSet(false, true)) return

        synchronized(captureLock) {
            pendingCapture?.let { pc ->
                pc.error = CamError("capture_failed", "Camera stopped")
                pc.rawImage?.close()
                pc.rawImage = null
                pc.latch.countDown()
            }
            pendingCapture = null
        }

        val closeLatch = CountDownLatch(1)
        camHandler.post {
            runCatching { captureSession?.stopRepeating() }
            runCatching { captureSession?.close() }
            captureSession = null
            runCatching { cameraDevice?.close() }
            cameraDevice = null
            closeLatch.countDown()
        }
        closeLatch.await(2, TimeUnit.SECONDS)

        runCatching { analysisReader?.close() }
        analysisReader = null
        runCatching { jpegReader?.close() }
        jpegReader = null
        runCatching { rawReader?.close() }
        rawReader = null

        renderer?.release()
        renderer = null
        previewSurface = null

        camThread.quitSafely()
        analysisThread.quitSafely()
        captureThread.quitSafely()
        emit(mapOf("type" to "state", "state" to "stopped"))
    }

    // -------------------------------------------------------------------------
    // Controls
    // -------------------------------------------------------------------------

    fun setControls(args: Map<String, Any?>): Map<String, Any?> {
        if (closed.get()) throw CamError("no_camera", "Camera session is stopped")
        val applied = mutableMapOf<String, Any?>()
        synchronized(stateLock) {
            (args["exposureMode"] as? String)?.let { mode ->
                exposureMode = if (mode == "manual" && cam.manualExposure) "manual" else "auto"
                applied["exposureMode"] = exposureMode
            }
            (args["iso"] as? Number)?.let { v ->
                val r = cam.isoRange
                iso = if (r != null) v.toInt().coerceIn(r.lower, r.upper) else v.toInt()
                applied["iso"] = iso.toDouble()
            }
            (args["exposureNs"] as? Number)?.let { v ->
                val r = cam.exposureRange
                exposureNs = if (r != null) v.toLong().coerceIn(r.lower, r.upper) else v.toLong()
                applied["exposureNs"] = exposureNs
            }
            (args["exposureBias"] as? Number)?.let { v ->
                val step = cam.biasStep
                val range = cam.biasRange
                exposureBias = if (step > 0.0 && range != null) {
                    val idx = (v.toDouble() / step).roundToInt().coerceIn(range.lower, range.upper)
                    idx * step
                } else 0.0
                applied["exposureBias"] = exposureBias
            }
            (args["focusMode"] as? String)?.let { mode ->
                focusMode = if (mode == "manual" && cam.manualFocus) "manual" else "auto"
                applied["focusMode"] = focusMode
            }
            (args["focusDistance"] as? Number)?.let { v ->
                focusDistance = v.toDouble().coerceIn(0.0, 1.0)
                applied["focusDistance"] = focusDistance
            }
            (args["wbMode"] as? String)?.let { mode ->
                wbMode = if (mode == "manual" && cam.manualWhiteBalance) "manual" else "auto"
                applied["wbMode"] = wbMode
            }
            (args["kelvin"] as? Number)?.let { v ->
                kelvin = v.toDouble().coerceIn(2000.0, 10000.0)
                applied["kelvin"] = kelvin
            }
            (args["tint"] as? Number)?.let { v ->
                tint = v.toDouble().coerceIn(-100.0, 100.0)
                applied["tint"] = tint
            }
            (args["zoom"] as? Number)?.let { v ->
                zoom = v.toDouble().coerceIn(cam.zoomMin, cam.zoomMax)
                applied["zoom"] = zoom
            }
        }
        updateRepeatingPreview()
        return mapOf("applied" to applied)
    }

    fun tapToFocus(x: Double, y: Double, lock: Boolean) {
        if (closed.get()) throw CamError("no_camera", "Camera session is stopped")
        val rect = uprightPointToMeteringRect(x.coerceIn(0.0, 1.0), y.coerceIn(0.0, 1.0))
        val maxAf = cam.chars.get(CameraCharacteristics.CONTROL_MAX_REGIONS_AF) ?: 0
        val maxAe = cam.chars.get(CameraCharacteristics.CONTROL_MAX_REGIONS_AE) ?: 0
        var runAfTrigger = false
        synchronized(stateLock) {
            afRegions = if (maxAf > 0) arrayOf(rect) else null
            aeRegions = if (maxAe > 0) arrayOf(rect) else null
            aeAfLocked = lock
            runAfTrigger = focusMode == "auto"
        }
        if (runAfTrigger) {
            camHandler.post {
                val dev = cameraDevice ?: return@post
                val sess = captureSession ?: return@post
                try {
                    val trigger = buildPreviewRequest(dev, afModeOverride = CameraMetadata.CONTROL_AF_MODE_AUTO)
                    trigger.set(CaptureRequest.CONTROL_AF_TRIGGER, CameraMetadata.CONTROL_AF_TRIGGER_START)
                    sess.capture(trigger.build(), repeatingCallback, camHandler)
                    val rep = buildPreviewRequest(
                        dev,
                        afModeOverride = if (lock) CameraMetadata.CONTROL_AF_MODE_AUTO else null,
                    )
                    sess.setRepeatingRequest(rep.build(), repeatingCallback, camHandler)
                } catch (e: Exception) {
                    Log.w(TAG, "tapToFocus failed", e)
                }
            }
        } else {
            updateRepeatingPreview()
        }
    }

    fun setTorch(on: Boolean) {
        if (closed.get()) return
        synchronized(stateLock) { torchEnabled = on && cam.flash }
        updateRepeatingPreview()
    }

    fun setVideoStabilization(mode: String) {
        if (closed.get()) return
        synchronized(stateLock) { videoStabilization = mode }
        updateRepeatingPreview()
    }

    fun startVideoRecording(
        outPath: String,
        width: Int,
        height: Int,
        fps: Int,
        codec: String,
        audio: Boolean,
        stabilization: String,
    ): Map<String, Any> {
        if (closed.get()) throw CamError("no_camera", "Camera session is stopped")
        val r = renderer ?: throw CamError("no_camera", "Preview renderer not ready")
        synchronized(stateLock) { videoStabilization = stabilization }
        updateRepeatingPreview()
        val rec = GlVideoRecorder(
            outPath = outPath,
            reqWidth = width,
            reqHeight = height,
            fps = fps,
            codecName = codec,
            enableAudio = audio,
            onAudioLevel = { db, peak ->
                emit(mapOf("type" to "audioLevel", "db" to db, "peakDb" to peak))
            },
        )
        r.startRecording(rec)
        emit(mapOf("type" to "videoStatus", "state" to "recording"))
        return mapOf("ok" to true, "audio" to rec.hasAudio, "fps" to fps)
    }

    fun stopVideoRecording(): Map<String, Any> {
        val r = renderer ?: throw CamError("not_recording", "Preview renderer not ready")
        val res = r.stopRecording() ?: throw CamError("not_recording", "No active video recording")
        emit(mapOf("type" to "videoStatus", "state" to "stopped"))
        return res
    }

    fun setAeAfLock(lock: Boolean) {
        if (closed.get()) throw CamError("no_camera", "Camera session is stopped")
        var unlockCancel = false
        synchronized(stateLock) {
            unlockCancel = aeAfLocked && !lock && focusMode == "auto"
            aeAfLocked = lock
            if (!lock) {
                afRegions = null
                aeRegions = null
            }
        }
        if (unlockCancel) {
            camHandler.post {
                val dev = cameraDevice ?: return@post
                val sess = captureSession ?: return@post
                try {
                    val cancel = buildPreviewRequest(dev)
                    cancel.set(CaptureRequest.CONTROL_AF_TRIGGER, CameraMetadata.CONTROL_AF_TRIGGER_CANCEL)
                    sess.capture(cancel.build(), repeatingCallback, camHandler)
                    sess.setRepeatingRequest(buildPreviewRequest(dev).build(), repeatingCallback, camHandler)
                } catch (e: Exception) {
                    Log.w(TAG, "unlock AE/AF failed", e)
                }
            }
        } else {
            updateRepeatingPreview()
        }
    }

    private fun updateRepeatingPreview() {
        camHandler.post {
            if (closed.get()) return@post
            val dev = cameraDevice ?: return@post
            val sess = captureSession ?: return@post
            try {
                val req = buildPreviewRequest(dev).build()
                sess.setRepeatingRequest(req, repeatingCallback, camHandler)
            } catch (e: Exception) {
                Log.w(TAG, "setRepeatingRequest failed", e)
            }
        }
    }

    private fun buildPreviewRequest(
        dev: CameraDevice,
        afModeOverride: Int? = null,
    ): CaptureRequest.Builder {
        val b = dev.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW)
        previewSurface?.let { b.addTarget(it) }
        analysisReader?.surface?.let { b.addTarget(it) }
        applyCommonControls(b, flashMode = null, afModeOverride = afModeOverride)
        return b
    }

    private fun applyCommonControls(
        b: CaptureRequest.Builder,
        flashMode: String?,
        afModeOverride: Int? = null,
    ) {
        b.set(CaptureRequest.CONTROL_MODE, CameraMetadata.CONTROL_MODE_AUTO)
        synchronized(stateLock) {
            // Exposure & flash
            if (exposureMode == "manual" && cam.manualExposure) {
                b.set(CaptureRequest.CONTROL_AE_MODE, CameraMetadata.CONTROL_AE_MODE_OFF)
                b.set(CaptureRequest.SENSOR_SENSITIVITY, iso)
                b.set(CaptureRequest.SENSOR_EXPOSURE_TIME, exposureNs)
                b.set(CaptureRequest.FLASH_MODE, CameraMetadata.FLASH_MODE_OFF)
            } else {
                val aeMode = when {
                    flashMode == "on" && cam.flash -> CameraMetadata.CONTROL_AE_MODE_ON_ALWAYS_FLASH
                    flashMode == "auto" && cam.flash -> CameraMetadata.CONTROL_AE_MODE_ON_AUTO_FLASH
                    else -> CameraMetadata.CONTROL_AE_MODE_ON
                }
                b.set(CaptureRequest.CONTROL_AE_MODE, aeMode)
                if (flashMode == "off" || !cam.flash) {
                    b.set(
                        CaptureRequest.FLASH_MODE,
                        if (torchEnabled && cam.flash) CameraMetadata.FLASH_MODE_TORCH else CameraMetadata.FLASH_MODE_OFF,
                    )
                }
                val step = cam.biasStep
                val range = cam.biasRange
                if (step > 0.0 && range != null) {
                    val idx = (exposureBias / step).roundToInt().coerceIn(range.lower, range.upper)
                    b.set(CaptureRequest.CONTROL_AE_EXPOSURE_COMPENSATION, idx)
                }
                b.set(CaptureRequest.CONTROL_AE_LOCK, aeAfLocked)
                aeRegions?.let { b.set(CaptureRequest.CONTROL_AE_REGIONS, it) }
            }

            // Focus
            if (focusMode == "manual" && cam.manualFocus) {
                b.set(CaptureRequest.CONTROL_AF_MODE, CameraMetadata.CONTROL_AF_MODE_OFF)
                val diopters = ((1.0 - focusDistance) * cam.minFocusDiopters).toFloat().coerceIn(0f, cam.minFocusDiopters)
                b.set(CaptureRequest.LENS_FOCUS_DISTANCE, diopters)
            } else {
                val afModes = cam.chars.get(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES) ?: intArrayOf()
                val desired = afModeOverride ?: when {
                    aeAfLocked && afModes.contains(CameraMetadata.CONTROL_AF_MODE_AUTO) ->
                        CameraMetadata.CONTROL_AF_MODE_AUTO
                    afModes.contains(CameraMetadata.CONTROL_AF_MODE_CONTINUOUS_PICTURE) ->
                        CameraMetadata.CONTROL_AF_MODE_CONTINUOUS_PICTURE
                    afModes.contains(CameraMetadata.CONTROL_AF_MODE_AUTO) ->
                        CameraMetadata.CONTROL_AF_MODE_AUTO
                    else -> CameraMetadata.CONTROL_AF_MODE_OFF
                }
                b.set(CaptureRequest.CONTROL_AF_MODE, desired)
                afRegions?.let { b.set(CaptureRequest.CONTROL_AF_REGIONS, it) }
            }

            // White balance
            if (wbMode == "manual" && cam.manualWhiteBalance) {
                b.set(CaptureRequest.CONTROL_AWB_MODE, CameraMetadata.CONTROL_AWB_MODE_OFF)
                b.set(CaptureRequest.COLOR_CORRECTION_MODE, CameraMetadata.COLOR_CORRECTION_MODE_TRANSFORM_MATRIX)
                b.set(CaptureRequest.COLOR_CORRECTION_GAINS, kelvinTintToGains(kelvin, tint))
                b.set(CaptureRequest.COLOR_CORRECTION_TRANSFORM, lastAutoTransform ?: IDENTITY_TRANSFORM)
            } else {
                b.set(CaptureRequest.CONTROL_AWB_MODE, CameraMetadata.CONTROL_AWB_MODE_AUTO)
                b.set(CaptureRequest.COLOR_CORRECTION_MODE, CameraMetadata.COLOR_CORRECTION_MODE_FAST)
            }

            // Zoom
            if (Build.VERSION.SDK_INT >= 30) {
                b.set(CaptureRequest.CONTROL_ZOOM_RATIO, zoom.toFloat())
            }

            // Genuine Optical Image Stabilisation (OIS) vs Electronic Stabilisation (EIS)
            val wantStab = videoStabilization != "off"
            if (cam.oisAvailable) {
                b.set(
                    CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE,
                    if (wantStab) CameraMetadata.LENS_OPTICAL_STABILIZATION_MODE_ON
                    else CameraMetadata.LENS_OPTICAL_STABILIZATION_MODE_OFF,
                )
            }
            if (cam.eisAvailable) {
                b.set(
                    CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE,
                    if (wantStab && !cam.oisAvailable) CameraMetadata.CONTROL_VIDEO_STABILIZATION_MODE_ON
                    else CameraMetadata.CONTROL_VIDEO_STABILIZATION_MODE_OFF,
                )
            } else {
                b.set(CaptureRequest.SCALER_CROP_REGION, cropRectForZoom(cam.activeArray, zoom))
            }

            // Optical stabilization
            if (cam.stabilization) {
                b.set(CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE, CameraMetadata.LENS_OPTICAL_STABILIZATION_MODE_ON)
            }
        }
    }

    // -------------------------------------------------------------------------
    // Repeating callback -> exposure (~4 Hz) & focus state events
    // -------------------------------------------------------------------------

    private val repeatingCallback = object : CameraCaptureSession.CaptureCallback() {
        override fun onCaptureCompleted(
            session: CameraCaptureSession,
            request: CaptureRequest,
            result: TotalCaptureResult,
        ) {
            if (closed.get()) return
            if (wbMode == "auto") {
                result.get(CaptureResult.COLOR_CORRECTION_TRANSFORM)?.let { lastAutoTransform = it }
            }

            // Focus state
            val afState = result.get(CaptureResult.CONTROL_AF_STATE)
            val mappedFocus = when (afState) {
                CaptureResult.CONTROL_AF_STATE_ACTIVE_SCAN,
                CaptureResult.CONTROL_AF_STATE_PASSIVE_SCAN -> "searching"
                CaptureResult.CONTROL_AF_STATE_FOCUSED_LOCKED -> if (aeAfLocked) "locked" else "focused"
                CaptureResult.CONTROL_AF_STATE_PASSIVE_FOCUSED -> "focused"
                CaptureResult.CONTROL_AF_STATE_NOT_FOCUSED_LOCKED,
                CaptureResult.CONTROL_AF_STATE_PASSIVE_UNFOCUSED -> "failed"
                CaptureResult.CONTROL_AF_STATE_INACTIVE -> if (focusMode == "manual") "locked" else null
                else -> null
            }
            if (mappedFocus != null && mappedFocus != lastFocusState) {
                lastFocusState = mappedFocus
                emit(mapOf("type" to "focus", "state" to mappedFocus))
            }

            // Exposure telemetry ~4 Hz
            val now = System.currentTimeMillis()
            if (now - lastExposureEmitMs >= 250) {
                lastExposureEmitMs = now
                val resIso = result.get(CaptureResult.SENSOR_SENSITIVITY)?.toDouble()
                val resExpNs = result.get(CaptureResult.SENSOR_EXPOSURE_TIME)
                val resAp = result.get(CaptureResult.LENS_APERTURE)?.toDouble() ?: cam.aperture
                val resDist = result.get(CaptureResult.LENS_FOCUS_DISTANCE)
                val lensPos = if (resDist != null && cam.minFocusDiopters > 0f) {
                    (1.0 - (resDist / cam.minFocusDiopters).toDouble().coerceIn(0.0, 1.0))
                } else 1.0
                val estKelvin = if (wbMode == "manual") {
                    kelvin
                } else {
                    result.get(CaptureResult.COLOR_CORRECTION_GAINS)?.let { gainsToKelvin(it) }
                }
                val activePhys = if (Build.VERSION.SDK_INT >= 29) {
                    result.get(CaptureResult.LOGICAL_MULTI_CAMERA_ACTIVE_PHYSICAL_ID) ?: cam.physicalId ?: cam.openId
                } else {
                    cam.physicalId ?: cam.openId
                }
                lastActivePhysicalId = activePhys
                emit(
                    mapOf(
                        "type" to "exposure",
                        "iso" to (resIso ?: 0.0),
                        "exposureSeconds" to ((resExpNs ?: 0L) / 1e9),
                        "aperture" to resAp,
                        "lensPosition" to lensPos,
                        "kelvin" to estKelvin,
                        "activePhysicalId" to activePhys,
                    )
                )
            }
        }
    }

    // -------------------------------------------------------------------------
    // Still capture (JPEG + optional DNG RAW)
    // -------------------------------------------------------------------------

    fun capture(
        dir: String,
        format: String,
        raw: Boolean,
        flash: String,
        mirrorFront: Boolean,
        quality: Double,
    ): Map<String, Any?> {
        if (closed.get()) throw CamError("no_camera", "Camera session is stopped")
        if (format != "jpeg") throw CamError("unsupported", "Format $format is not supported on Android")

        val outDir = File(dir)
        if (!outDir.exists() && !outDir.mkdirs()) {
            throw CamError("io_error", "Cannot create capture directory: $dir")
        }
        val freeBytes = try { StatFs(outDir.absolutePath).availableBytes } catch (_: Exception) { Long.MAX_VALUE }
        if (freeBytes < 10_000_000L) {
            throw CamError("storage_full", "Insufficient storage space")
        }

        val dev = cameraDevice ?: throw CamError("no_camera", "Camera device not open")
        val sess = captureSession ?: throw CamError("no_camera", "Capture session not active")

        val canRaw = raw && rawSessionSupported && rawReader != null
        val rawFallbackReason = when {
            !raw -> null
            !cam.raw -> "Camera does not support RAW_SENSOR output"
            !rawSessionSupported || rawReader == null -> "RAW stream unavailable in this camera configuration"
            else -> null
        }

        val devRot = sensors.deviceRotation
        val jpegOrientation = if (cam.isFront) {
            (cam.sensorOrientation - devRot + 360) % 360
        } else {
            (cam.sensorOrientation + devRot) % 360
        }

        val pc = PendingCapture(
            dir = dir,
            wantRaw = canRaw,
            rawFallbackReason = rawFallbackReason,
            mirrorFront = mirrorFront && cam.isFront,
            jpegOrientation = jpegOrientation,
        )
        synchronized(captureLock) {
            if (pendingCapture != null) throw CamError("capture_failed", "Capture already in progress")
            pendingCapture = pc
        }

        try {
            // Brief AE precapture if flash is requested in auto exposure mode
            val needsPrecapture = cam.flash && exposureMode == "auto" && (flash == "on" || flash == "auto")
            if (needsPrecapture) {
                runAePrecapture(dev, sess, flash)
            }

            // Fire still capture on camera thread
            val submitLatch = CountDownLatch(1)
            var submitErr: CamError? = null
            camHandler.post {
                try {
                    val b = dev.createCaptureRequest(CameraDevice.TEMPLATE_STILL_CAPTURE)
                    applyCommonControls(b, flashMode = flash)
                    b.set(CaptureRequest.JPEG_QUALITY, (quality.coerceIn(0.0, 1.0) * 100.0).roundToInt().coerceIn(1, 100).toByte())
                    b.set(CaptureRequest.JPEG_ORIENTATION, jpegOrientation)
                    if (highResActive && Build.VERSION.SDK_INT >= 31) {
                        b.set(CaptureRequest.SENSOR_PIXEL_MODE, CameraMetadata.SENSOR_PIXEL_MODE_MAXIMUM_RESOLUTION)
                    }
                    jpegReader?.surface?.let { b.addTarget(it) }
                    if (canRaw) rawReader?.surface?.let { b.addTarget(it) }

                    sess.capture(b.build(), object : CameraCaptureSession.CaptureCallback() {
                        override fun onCaptureCompleted(
                            session: CameraCaptureSession,
                            request: CaptureRequest,
                            result: TotalCaptureResult,
                        ) {
                            synchronized(captureLock) {
                                if (pendingCapture === pc) {
                                    pc.totalResult = result
                                    if (pc.isReady()) pc.latch.countDown()
                                }
                            }
                        }

                        override fun onCaptureFailed(
                            session: CameraCaptureSession,
                            request: CaptureRequest,
                            failure: CaptureFailure,
                        ) {
                            synchronized(captureLock) {
                                if (pendingCapture === pc) {
                                    pc.error = CamError("capture_failed", "Camera2 capture failed (reason ${failure.reason})")
                                    pc.latch.countDown()
                                }
                            }
                        }
                    }, camHandler)
                } catch (e: Exception) {
                    submitErr = CamError("capture_failed", e.message ?: "Failed to submit capture request")
                }
                submitLatch.countDown()
            }
            submitLatch.await(3, TimeUnit.SECONDS)
            submitErr?.let { throw it }

            if (!pc.latch.await(10, TimeUnit.SECONDS)) {
                throw CamError("capture_failed", "Still capture timed out")
            }
            pc.error?.let { throw it }

            val jpegBytes = pc.jpegBytes ?: throw CamError("capture_failed", "No JPEG data received")
            val totalResult = pc.totalResult ?: throw CamError("capture_failed", "No capture metadata received")
            val rawImage = pc.rawImage

            val stamp = SimpleDateFormat("yyyyMMdd_HHmmss_SSS", Locale.US).format(Date())
            val jpegFile = File(outDir, "STILL_$stamp.jpg")
            try {
                FileOutputStream(jpegFile).use { it.write(jpegBytes) }
            } catch (e: Exception) {
                throw ImageIO.mapIo(e)
            }

            // Read EXIF orientation and optionally apply horizontal mirror for front camera
            var finalExifOrientation = ExifInterface.ORIENTATION_NORMAL
            try {
                val exif = ExifInterface(jpegFile.absolutePath)
                val current = exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
                finalExifOrientation = if (pc.mirrorFront) flipHorizontalOrientation(current) else current
                if (pc.mirrorFront) {
                    exif.setAttribute(ExifInterface.TAG_ORIENTATION, finalExifOrientation.toString())
                }
                exif.setAttribute(ExifInterface.TAG_SOFTWARE, "STILL.")
                exif.saveAttributes()
            } catch (e: Exception) {
                Log.w(TAG, "EXIF update failed", e)
            }

            // Write DNG if captured
            var rawPath: String? = null
            var effectiveFallback = pc.rawFallbackReason
            if (rawImage != null) {
                val dngFile = File(outDir, "STILL_$stamp.dng")
                try {
                    DngCreator(cam.chars, totalResult).use { dng ->
                        dng.setOrientation(exifOrientationForDegrees(jpegOrientation, pc.mirrorFront))
                        FileOutputStream(dngFile).use { os -> dng.writeImage(os, rawImage) }
                    }
                    rawPath = dngFile.absolutePath
                } catch (e: Exception) {
                    Log.w(TAG, "DNG write failed", e)
                    runCatching { dngFile.delete() }
                    effectiveFallback = "DNG write failed: ${e.message}"
                } finally {
                    rawImage.close()
                }
            }

            // Dimensions of JPEG
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(jpegFile.absolutePath, bounds)
            val width = bounds.outWidth
            val height = bounds.outHeight

            val resIso = totalResult.get(CaptureResult.SENSOR_SENSITIVITY)?.toDouble()
            val resExpNs = totalResult.get(CaptureResult.SENSOR_EXPOSURE_TIME)
            val resFocal = totalResult.get(CaptureResult.LENS_FOCAL_LENGTH)?.toDouble() ?: cam.focalLengthMm
            val resAperture = totalResult.get(CaptureResult.LENS_APERTURE)?.toDouble() ?: cam.aperture
            val flashFired = totalResult.get(CaptureResult.FLASH_STATE) == CaptureResult.FLASH_STATE_FIRED
            val wbKelvin = if (wbMode == "manual") {
                kelvin
            } else {
                totalResult.get(CaptureResult.COLOR_CORRECTION_GAINS)?.let { gainsToKelvin(it) }
            }
            val isoDate = ZonedDateTime.now().format(DateTimeFormatter.ISO_OFFSET_DATE_TIME)

            val meta = mapOf<String, Any?>(
                "iso" to resIso,
                "exposureSeconds" to resExpNs?.let { it / 1e9 },
                "focalLengthMm" to resFocal,
                "focalLength35mm" to cam.focalLength35mm,
                "aperture" to resAperture,
                "exposureBias" to (if (exposureMode == "auto") exposureBias else null),
                "whiteBalanceKelvin" to wbKelvin,
                "flashFired" to flashFired,
                "lens" to (cam.toMap()["label"] as? String),
                "make" to Build.MANUFACTURER,
                "model" to Build.MODEL,
                "software" to "STILL.",
                "camera" to (if (cam.isFront) "front" else "back"),
                "dateTimeOriginal" to isoDate,
                "exifOrientation" to finalExifOrientation,
                "mirrored" to pc.mirrorFront,
            )

            return mapOf(
                "originalPath" to jpegFile.absolutePath,
                "rawPath" to rawPath,
                "width" to width,
                "height" to height,
                "format" to "jpeg",
                "rawFallbackReason" to effectiveFallback,
                "meta" to meta,
            )
        } finally {
            synchronized(captureLock) {
                if (pendingCapture === pc) {
                    pc.rawImage?.let { runCatching { it.close() } }
                    pc.rawImage = null
                    pendingCapture = null
                }
            }
            // Restore repeating preview (especially after flash precapture)
            updateRepeatingPreview()
        }
    }

    private fun runAePrecapture(dev: CameraDevice, sess: CameraCaptureSession, flash: String) {
        val latch = CountDownLatch(1)
        camHandler.post {
            try {
                val b = buildPreviewRequest(dev)
                applyCommonControls(b, flashMode = flash)
                b.set(CaptureRequest.CONTROL_AE_PRECAPTURE_TRIGGER, CameraMetadata.CONTROL_AE_PRECAPTURE_TRIGGER_START)
                sess.capture(b.build(), object : CameraCaptureSession.CaptureCallback() {
                    private fun checkDone(r: CaptureResult) {
                        val ae = r.get(CaptureResult.CONTROL_AE_STATE)
                        if (ae == null ||
                            ae == CaptureResult.CONTROL_AE_STATE_CONVERGED ||
                            ae == CaptureResult.CONTROL_AE_STATE_FLASH_REQUIRED ||
                            ae == CaptureResult.CONTROL_AE_STATE_LOCKED
                        ) {
                            latch.countDown()
                        }
                    }

                    override fun onCaptureProgressed(s: CameraCaptureSession, req: CaptureRequest, r: CaptureResult) {
                        checkDone(r)
                    }

                    override fun onCaptureCompleted(s: CameraCaptureSession, req: CaptureRequest, r: TotalCaptureResult) {
                        checkDone(r)
                    }

                    override fun onCaptureFailed(s: CameraCaptureSession, req: CaptureRequest, f: CaptureFailure) {
                        latch.countDown()
                    }
                }, camHandler)
            } catch (e: Exception) {
                latch.countDown()
            }
        }
        latch.await(1500, TimeUnit.MILLISECONDS)
    }

    private fun onJpegImage(reader: ImageReader) {
        val img = reader.acquireLatestImage() ?: return
        try {
            val buf = img.planes[0].buffer
            val bytes = ByteArray(buf.remaining())
            buf.get(bytes)
            synchronized(captureLock) {
                val pc = pendingCapture
                if (pc != null && pc.jpegBytes == null) {
                    pc.jpegBytes = bytes
                    if (pc.isReady()) pc.latch.countDown()
                }
            }
        } finally {
            img.close()
        }
    }

    private fun onRawImage(reader: ImageReader) {
        val img = reader.acquireLatestImage() ?: return
        var kept = false
        synchronized(captureLock) {
            val pc = pendingCapture
            if (pc != null && pc.wantRaw && pc.rawImage == null) {
                pc.rawImage = img
                kept = true
                if (pc.isReady()) pc.latch.countDown()
            }
        }
        if (!kept) img.close()
    }

    // -------------------------------------------------------------------------
    // YUV Analysis (~10 Hz, <= 160x213 upright luma)
    // -------------------------------------------------------------------------

    private fun onAnalysisImage(reader: ImageReader) {
        val img = reader.acquireLatestImage() ?: return
        try {
            if (closed.get()) return
            val now = System.currentTimeMillis()
            if (now - lastAnalysisEmitMs < 100) return
            lastAnalysisEmitMs = now

            val sw = img.width
            val sh = img.height
            val swap = cam.sensorOrientation % 180 == 90
            val rawUw = if (swap) sh else sw
            val rawUh = if (swap) sw else sh

            // Fit within <= 160 x 213 preserving aspect ratio
            val scale = min(1.0, min(160.0 / rawUw, 213.0 / rawUh))
            val uw = max(1, (rawUw * scale).roundToInt())
            val uh = max(1, (rawUh * scale).roundToInt())

            val yPlane = img.planes[0]
            val yBuf = yPlane.buffer
            val rowStride = yPlane.rowStride
            val pixelStride = yPlane.pixelStride
            val out = ByteArray(uw * uh)
            val rgba = ByteArray(uw * uh * 4)
            val up = img.planes[1]; val vp = img.planes[2]
            val rot = cam.sensorOrientation
            val mirror = cam.isFront

            var idx = 0
            for (oy in 0 until uh) {
                for (ox in 0 until uw) {
                    val mx = if (mirror) (uw - 1 - ox) else ox
                    val sx: Int
                    val sy: Int
                    when (rot) {
                        90 -> {
                            sx = (oy * sw) / uh
                            sy = ((uw - 1 - mx) * sh) / uw
                        }
                        270 -> {
                            sx = ((uh - 1 - oy) * sw) / uh
                            sy = (mx * sh) / uw
                        }
                        180 -> {
                            sx = ((uw - 1 - mx) * sw) / uw
                            sy = ((uh - 1 - oy) * sh) / uh
                        }
                        else -> {
                            sx = (mx * sw) / uw
                            sy = (oy * sh) / uh
                        }
                    }
                    val pos = sy.coerceIn(0, sh - 1) * rowStride + sx.coerceIn(0, sw - 1) * pixelStride
                    val yy = (yBuf.get(pos).toInt() and 255)
                    val uu = (up.buffer.get((sy/2)*up.rowStride+(sx/2)*up.pixelStride).toInt() and 255)-128
                    val vv = (vp.buffer.get((sy/2)*vp.rowStride+(sx/2)*vp.pixelStride).toInt() and 255)-128
                    val lum = 1.164 * (yy-16)
                    rgba[idx*4] = (lum+1.596*vv).roundToInt().coerceIn(0,255).toByte()
                    rgba[idx*4+1] = (lum-.392*uu-.813*vv).roundToInt().coerceIn(0,255).toByte()
                    rgba[idx*4+2] = (lum+2.017*uu).roundToInt().coerceIn(0,255).toByte()
                    rgba[idx*4+3] = 255.toByte()
                    out[idx++] = yy.toByte()
                }
            }

            emit(
                mapOf(
                    "type" to "analysis",
                    "width" to uw,
                    "height" to uh,
                    "luma" to out,
                    "rgba" to rgba,
                )
            )
        } catch (t: Throwable) {
            Log.w(TAG, "analysis frame error", t)
        } finally {
            img.close()
        }
    }

    // -------------------------------------------------------------------------
    // Size & coordinate helpers
    // -------------------------------------------------------------------------

    private fun pickPreviewSize(): Size {
        val (maxLong, maxShort) = when (quality) {
            "low" -> 640 to 480
            "balanced" -> 960 to 720
            else -> 1280 to 960
        }
        val sizes = cam.map?.getOutputSizes(SurfaceTexture::class.java)?.toList()
            ?: return Size(maxLong, maxShort)
        val targetAspect = cam.maxJpeg?.let { it.width.toDouble() / it.height } ?: (4.0 / 3.0)
        val fitting = sizes.filter { max(it.width, it.height) <= maxLong && min(it.width, it.height) <= maxShort }
        val pool = if (fitting.isNotEmpty()) fitting else listOf(sizes.minBy { it.width.toLong() * it.height })
        return pool.maxWith(
            compareBy<Size> { sz ->
                val ar = sz.width.toDouble() / sz.height
                val diff = abs(ar - targetAspect)
                if (diff < 0.08) 1 else 0
            }.thenBy { it.width.toLong() * it.height }
        )
    }

    private fun pickAnalysisSize(preview: Size): Size {
        val sizes = cam.map?.getOutputSizes(ImageFormat.YUV_420_888)?.toList() ?: return Size(320, 240)
        val targetAspect = preview.width.toDouble() / preview.height
        val candidates = sizes.filter { max(it.width, it.height) >= 160 }
        val pool = if (candidates.isNotEmpty()) candidates else sizes
        return pool.minWith(
            compareBy<Size> { sz ->
                val ar = sz.width.toDouble() / sz.height
                if (abs(ar - targetAspect) < 0.1) 0 else 1
            }.thenBy { it.width.toLong() * it.height }
        )
    }

    private fun uprightPointToMeteringRect(u: Double, v: Double): MeteringRectangle {
        val mu = if (cam.isFront) (1.0 - u) else u
        val sxNorm: Double
        val syNorm: Double
        when (cam.sensorOrientation) {
            90 -> {
                sxNorm = v
                syNorm = 1.0 - mu
            }
            270 -> {
                sxNorm = 1.0 - v
                syNorm = mu
            }
            180 -> {
                sxNorm = 1.0 - mu
                syNorm = 1.0 - v
            }
            else -> {
                sxNorm = mu
                syNorm = v
            }
        }
        // With zoomRatio (API 30+) regions use the post-zoom field of view.
        // Older devices use sensor coordinates within the digital crop.
        val active = if (Build.VERSION.SDK_INT >= 30) cam.activeArray
            else synchronized(stateLock) { cropRectForZoom(cam.activeArray, zoom) }
        val cx = active.left + (sxNorm * active.width()).roundToInt()
        val cy = active.top + (syNorm * active.height()).roundToInt()
        val halfW = max(1, (active.width() * 0.06).roundToInt())
        val halfH = max(1, (active.height() * 0.06).roundToInt())
        val rect = Rect(
            (cx - halfW).coerceIn(active.left, active.right - 1),
            (cy - halfH).coerceIn(active.top, active.bottom - 1),
            (cx + halfW).coerceIn(active.left + 1, active.right),
            (cy + halfH).coerceIn(active.top + 1, active.bottom),
        )
        return MeteringRectangle(rect, MeteringRectangle.METERING_WEIGHT_MAX - 1)
    }

    private fun cropRectForZoom(active: Rect, zoom: Double): Rect {
        val z = zoom.coerceAtLeast(1.0)
        val w = (active.width() / z).roundToInt().coerceAtLeast(1)
        val h = (active.height() / z).roundToInt().coerceAtLeast(1)
        val cx = active.centerX()
        val cy = active.centerY()
        return Rect(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2)
    }

    companion object {
        private const val TAG = "StillCam2"

        private val IDENTITY_TRANSFORM = ColorSpaceTransform(
            arrayOf(
                Rational(1, 1), Rational(0, 1), Rational(0, 1),
                Rational(0, 1), Rational(1, 1), Rational(0, 1),
                Rational(0, 1), Rational(0, 1), Rational(1, 1),
            )
        )

        /** Convert Kelvin (2000..10000) + tint (-100..100) to Camera2 RGGB white-balance gains. */
        fun kelvinTintToGains(kelvin: Double, tint: Double): RggbChannelVector {
            val temp = kelvin.coerceIn(2000.0, 10000.0) / 100.0
            val r: Double = if (temp <= 66.0) {
                255.0
            } else {
                (329.698727446 * (temp - 60.0).pow(-0.1332047592)).coerceIn(1.0, 255.0)
            }
            val g: Double = if (temp <= 66.0) {
                (99.4708025861 * ln(temp) - 161.1195681661).coerceIn(1.0, 255.0)
            } else {
                (288.1221695283 * (temp - 60.0).pow(-0.0755148492)).coerceIn(1.0, 255.0)
            }
            val b: Double = when {
                temp >= 66.0 -> 255.0
                temp <= 19.0 -> 1.0
                else -> (138.5177312231 * ln(temp - 10.0) - 305.0447927307).coerceIn(1.0, 255.0)
            }
            // White balance gains are inversely proportional to illuminant chromaticity, normalized to green = 1.
            // Positive tint pushes toward magenta (reduces green gain slightly); negative toward green.
            val tintFactor = 1.0 - (tint.coerceIn(-100.0, 100.0) / 250.0)
            val rGain = ((255.0 / r) * (g / 255.0) * 1.6).coerceIn(0.5, 4.0).toFloat()
            val gGain = tintFactor.coerceIn(0.5, 2.0).toFloat()
            val bGain = ((255.0 / b) * (g / 255.0) * 1.6).coerceIn(0.5, 4.0).toFloat()
            return RggbChannelVector(rGain, gGain, gGain, bGain)
        }

        /** Rough estimate of correlated color temperature from Camera2 RGGB gains for live telemetry. */
        fun gainsToKelvin(gains: RggbChannelVector): Double {
            val r = gains.red.toDouble().coerceAtLeast(0.01)
            val b = gains.blue.toDouble().coerceAtLeast(0.01)
            val ratio = r / b
            // Empirically ~1.0 at ~5500K, higher R/B -> warmer (higher K setting in WB), lower R/B -> cooler
            return (5500.0 * ratio.pow(0.65)).coerceIn(2000.0, 10000.0)
        }

        fun flipHorizontalOrientation(o: Int): Int = when (o) {
            ExifInterface.ORIENTATION_NORMAL -> ExifInterface.ORIENTATION_FLIP_HORIZONTAL
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> ExifInterface.ORIENTATION_NORMAL
            ExifInterface.ORIENTATION_ROTATE_180 -> ExifInterface.ORIENTATION_FLIP_VERTICAL
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> ExifInterface.ORIENTATION_ROTATE_180
            ExifInterface.ORIENTATION_ROTATE_90 -> ExifInterface.ORIENTATION_TRANSPOSE
            ExifInterface.ORIENTATION_TRANSPOSE -> ExifInterface.ORIENTATION_ROTATE_90
            ExifInterface.ORIENTATION_ROTATE_270 -> ExifInterface.ORIENTATION_TRANSVERSE
            ExifInterface.ORIENTATION_TRANSVERSE -> ExifInterface.ORIENTATION_ROTATE_270
            else -> ExifInterface.ORIENTATION_FLIP_HORIZONTAL
        }

        fun exifOrientationForDegrees(deg: Int, mirror: Boolean): Int {
            val base = when (((deg % 360) + 360) % 360) {
                90 -> ExifInterface.ORIENTATION_ROTATE_90
                180 -> ExifInterface.ORIENTATION_ROTATE_180
                270 -> ExifInterface.ORIENTATION_ROTATE_270
                else -> ExifInterface.ORIENTATION_NORMAL
            }
            return if (mirror) flipHorizontalOrientation(base) else base
        }
    }
}
