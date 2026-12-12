package app.still.still

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaActionSound
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.StatFs
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import io.flutter.view.TextureRegistry
import java.util.concurrent.Executors

class CameraPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {

    private lateinit var ctx: Context
    private lateinit var textureRegistry: TextureRegistry
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null

    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var pendingPermResult: MethodChannel.Result? = null

    private val mainHandler = Handler(Looper.getMainLooper())
    private val cameraExecutor = Executors.newSingleThreadExecutor { r -> Thread(r, "still-cam-ops") }
    private val ioExecutor = Executors.newFixedThreadPool(2) { r -> Thread(r, "still-io") }

    private val lutState = LutState()
    private lateinit var sensors: DeviceSensors
    @Volatile private var eventSink: EventChannel.EventSink? = null

    private val sessionLock = Any()
    private var session: Camera2Session? = null
    private var textureEntry: TextureRegistry.SurfaceTextureEntry? = null

    @Volatile private var shutterSound: MediaActionSound? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        ctx = binding.applicationContext
        textureRegistry = binding.textureRegistry
        sensors = DeviceSensors(ctx, ::emitEvent)

        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        eventChannel?.setStreamHandler(null)
        eventChannel = null
        sensors.setActive(false)
        eventSink = null

        stopSessionSync()
        shutterSound?.release()
        shutterSound = null
        cameraExecutor.shutdown()
        ioExecutor.shutdown()
    }

    // -------------------------------------------------------------------------
    // ActivityAware + Runtime Permissions
    // -------------------------------------------------------------------------

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        activity = null
        pendingPermResult?.let { res ->
            pendingPermResult = null
            res.success(permissionStatusMap())
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode == REQ_AUDIO_PERMISSION) {
            val pending = pendingAudioPermResult ?: return true
            pendingAudioPermResult = null
            val granted = ContextCompat.checkSelfPermission(ctx, Manifest.permission.RECORD_AUDIO) ==
                PackageManager.PERMISSION_GRANTED
            pending.success(mapOf("granted" to granted))
            return true
        }
        if (requestCode != REQ_CAMERA_PERMISSION) return false
        val pending = pendingPermResult ?: return true
        pendingPermResult = null
        pending.success(permissionStatusMap())
        return true
    }

    private fun permissionStatusMap(): Map<String, String> {
        val granted = ContextCompat.checkSelfPermission(ctx, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED
        val camStatus = if (granted) {
            "granted"
        } else {
            val prefs = ctx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            if (prefs.getBoolean(KEY_CAMERA_REQUESTED, false)) "denied" else "notDetermined"
        }
        // On Android 10+ (minSdk 29), inserting into MediaStore Pictures/STILL. needs no storage permission.
        return mapOf("camera" to camStatus, "photoAdd" to "granted")
    }

    // -------------------------------------------------------------------------
    // EventChannel.StreamHandler
    // -------------------------------------------------------------------------

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        sensors.setActive(true)
    }

    override fun onCancel(arguments: Any?) {
        sensors.setActive(false)
        eventSink = null
    }

    private fun emitEvent(event: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(event)
        }
    }

    // -------------------------------------------------------------------------
    // MethodChannel.MethodCallHandler
    // -------------------------------------------------------------------------

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getPermissionStatus" -> result.success(permissionStatusMap())

            "requestPermission" -> handleRequestPermission(result)

            "openSettings" -> {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", ctx.packageName, null)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                ctx.startActivity(intent)
                result.success(null)
            }

            "getCapabilities" -> runBg(cameraExecutor, result) {
                mapOf(
                    "platform" to "android",
                    "diagnostics" to CameraCapabilities.diagnostics(ctx),
                    "cameras" to CameraCapabilities.enumerate(ctx).map { it.toMap() },
                )
            }

            "start" -> handleStart(call, result)

            "stop" -> runBg(cameraExecutor, result) {
                stopSessionSync()
                null
            }

            "setLut" -> {
                val size = (call.argument<Number>("size")?.toInt()) ?: 0
                val data = call.argument<ByteArray>("data")
                val vignette = (call.argument<Number>("vignette")?.toDouble() ?: 0.0).coerceIn(0.0, 1.0).toFloat()
                val feather = (call.argument<Number>("vignetteFeather")?.toDouble() ?: 0.0).coerceIn(0.0, 1.0).toFloat()
                val enabled = call.argument<Boolean>("enabled") ?: true
                lutState.size = size
                lutState.data = data
                lutState.vignette = vignette
                lutState.feather = feather
                lutState.enabled = enabled
                synchronized(sessionLock) { session?.notifyLutChanged() }
                result.success(null)
            }

            "setControls" -> {
                @Suppress("UNCHECKED_CAST")
                val args = (call.arguments as? Map<String, Any?>) ?: emptyMap()
                runBg(cameraExecutor, result) {
                    val s = synchronized(sessionLock) { session }
                        ?: throw CamError("no_camera", "Camera is not running")
                    s.setControls(args)
                }
            }

            "tapToFocus" -> {
                val x = call.argument<Number>("x")?.toDouble()
                val y = call.argument<Number>("y")?.toDouble()
                val lock = call.argument<Boolean>("lock") ?: false
                if (x == null || y == null) {
                    result.error("invalid_args", "tapToFocus requires x and y", null)
                    return
                }
                runBg(cameraExecutor, result) {
                    val s = synchronized(sessionLock) { session }
                        ?: throw CamError("no_camera", "Camera is not running")
                    s.tapToFocus(x, y, lock)
                    null
                }
            }

            "setAeAfLock" -> {
                val lock = call.argument<Boolean>("lock")
                if (lock == null) {
                    result.error("invalid_args", "setAeAfLock requires lock", null)
                    return
                }
                runBg(cameraExecutor, result) {
                    val s = synchronized(sessionLock) { session }
                        ?: throw CamError("no_camera", "Camera is not running")
                    s.setAeAfLock(lock)
                    null
                }
            }

            "capture" -> {
                val dir = call.argument<String>("dir")
                val format = call.argument<String>("format") ?: "jpeg"
                val raw = call.argument<Boolean>("raw") ?: false
                val flash = call.argument<String>("flash") ?: "off"
                val mirrorFront = call.argument<Boolean>("mirrorFront") ?: false
                val quality = call.argument<Number>("quality")?.toDouble() ?: 0.95
                if (dir.isNullOrEmpty()) {
                    result.error("invalid_args", "capture requires dir", null)
                    return
                }
                runBg(cameraExecutor, result) {
                    val s = synchronized(sessionLock) { session }
                        ?: throw CamError("no_camera", "Camera is not running")
                    s.capture(dir, format, raw, flash, mirrorFront, quality)
                }
            }

            "decodeUpright" -> {
                val path = call.argument<String>("path")
                val maxDimension = call.argument<Number>("maxDimension")?.toInt()
                if (path.isNullOrEmpty()) {
                    result.error("invalid_args", "decodeUpright requires path", null)
                    return
                }
                runBg(ioExecutor, result) {
                    ImageIO.decodeUpright(ctx, path, maxDimension)
                }
            }

            "encodeImage" -> {
                val rawPath = call.argument<String>("rawPath")
                val width = call.argument<Number>("width")?.toInt()
                val height = call.argument<Number>("height")?.toInt()
                val format = call.argument<String>("format") ?: "jpeg"
                val quality = call.argument<Number>("quality")?.toDouble() ?: 0.95
                val exifSourcePath = call.argument<String>("exifSourcePath")
                val outPath = call.argument<String>("outPath")
                val software = call.argument<String>("software") ?: "STILL."
                if (rawPath.isNullOrEmpty() || width == null || height == null || outPath.isNullOrEmpty()) {
                    result.error("invalid_args", "encodeImage missing required arguments", null)
                    return
                }
                runBg(ioExecutor, result) {
                    ImageIO.encodeImage(rawPath, width, height, format, quality, exifSourcePath, outPath, software)
                }
            }

            "saveToLibrary" -> {
                val path = call.argument<String>("path")
                val mime = call.argument<String>("mime") ?: "image/jpeg"
                val rawDngPath = call.argument<String>("rawDngPath")
                val album = call.argument<String>("album") ?: "STILL."
                if (path.isNullOrEmpty()) {
                    result.error("invalid_args", "saveToLibrary requires path", null)
                    return
                }
                runBg(ioExecutor, result) {
                    ImageIO.saveToLibrary(ctx, path, mime, rawDngPath, album)
                }
            }

            "playShutterSound" -> runBg(ioExecutor, result) {
                val sound = shutterSound ?: MediaActionSound().also {
                    it.load(MediaActionSound.SHUTTER_CLICK)
                    shutterSound = it
                }
                sound.play(MediaActionSound.SHUTTER_CLICK)
                null
            }

            "getDeviceStatus" -> runBg(ioExecutor, result) {
                val pm = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
                val freeBytes = try { StatFs(ctx.filesDir.absolutePath).availableBytes } catch (_: Exception) { 0L }
                mapOf(
                    "thermal" to DeviceSensors.thermalName(pm.currentThermalStatus),
                    "freeBytes" to freeBytes,
                    "lowPower" to pm.isPowerSaveMode,
                )
            }

            "requestAudioPermission" -> handleRequestAudioPermission(result)

            "setTorch" -> {
                val on = call.argument<Boolean>("on") ?: false
                runBg(cameraExecutor, result) {
                    synchronized(sessionLock) { session }?.setTorch(on)
                    null
                }
            }

            "setVideoStabilization" -> {
                val mode = call.argument<String>("mode") ?: "off"
                runBg(cameraExecutor, result) {
                    synchronized(sessionLock) { session }?.setVideoStabilization(mode)
                    null
                }
            }

            "startVideoRecording" -> {
                val outPath = call.argument<String>("outPath")
                val w = call.argument<Number>("width")?.toInt() ?: 1920
                val h = call.argument<Number>("height")?.toInt() ?: 1080
                val fps = call.argument<Number>("fps")?.toInt() ?: 30
                val codec = call.argument<String>("codec") ?: "h264"
                val reqAudio = call.argument<Boolean>("audio") ?: true
                val stab = call.argument<String>("stabilization") ?: "standard"
                if (outPath.isNullOrEmpty()) {
                    result.error("invalid_args", "startVideoRecording requires outPath", null)
                    return
                }
                val hasMic = ContextCompat.checkSelfPermission(ctx, Manifest.permission.RECORD_AUDIO) ==
                    PackageManager.PERMISSION_GRANTED
                runBg(cameraExecutor, result) {
                    val s = synchronized(sessionLock) { session }
                        ?: throw CamError("no_camera", "Camera is not running")
                    s.startVideoRecording(outPath, w, h, fps, codec, reqAudio && hasMic, stab)
                }
            }

            "stopVideoRecording" -> runBg(cameraExecutor, result) {
                val s = synchronized(sessionLock) { session }
                    ?: throw CamError("not_recording", "Camera is not running")
                s.stopVideoRecording()
            }

            "saveVideoToLibrary" -> {
                val path = call.argument<String>("path")
                val album = call.argument<String>("album") ?: "STILL."
                if (path.isNullOrEmpty()) {
                    result.error("invalid_args", "saveVideoToLibrary requires path", null)
                    return
                }
                runBg(ioExecutor, result) {
                    ImageIO.saveVideoToLibrary(ctx, path, album)
                }
            }

            else -> result.notImplemented()
        }
    }

    private var pendingAudioPermResult: MethodChannel.Result? = null

    private fun handleRequestAudioPermission(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(ctx, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
            result.success(mapOf("granted" to true))
            return
        }
        val act = activity
        if (act == null) {
            result.success(mapOf("granted" to false))
            return
        }
        pendingAudioPermResult = result
        ActivityCompat.requestPermissions(act, arrayOf(Manifest.permission.RECORD_AUDIO), REQ_AUDIO_PERMISSION)
    }

    private fun handleRequestPermission(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(ctx, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            result.success(permissionStatusMap())
            return
        }
        val act = activity
        if (act == null) {
            result.success(permissionStatusMap())
            return
        }
        if (pendingPermResult != null) {
            result.error("invalid_args", "Permission request already in progress", null)
            return
        }
        pendingPermResult = result
        ctx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_CAMERA_REQUESTED, true).apply()
        ActivityCompat.requestPermissions(act, arrayOf(Manifest.permission.CAMERA), REQ_CAMERA_PERMISSION)
    }

    private fun handleStart(call: MethodCall, result: MethodChannel.Result) {
        val cameraId = call.argument<String>("cameraId")
        val quality = call.argument<String>("quality") ?: "high"
        val highRes = call.argument<Boolean>("highRes") ?: false
        if (cameraId.isNullOrEmpty()) {
            result.error("invalid_args", "start requires cameraId", null)
            return
        }
        if (ContextCompat.checkSelfPermission(ctx, Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            result.error("permission_denied", "Camera permission not granted", null)
            return
        }
        // Create Flutter SurfaceTextureEntry on main thread
        val entry = textureRegistry.createSurfaceTexture()
        runBg(cameraExecutor, result) {
            try {
                stopSessionSync()
                val cam = CameraCapabilities.find(ctx, cameraId)
                    ?: throw CamError("no_camera", "Camera not found: $cameraId")
                val s = Camera2Session(ctx, cam, entry.surfaceTexture(), quality, highRes, lutState, sensors, ::emitEvent)
                val size = s.start()
                synchronized(sessionLock) {
                    session = s
                    textureEntry = entry
                }
                mapOf(
                    "textureId" to entry.id(),
                    "width" to size.width,
                    "height" to size.height,
                )
            } catch (t: Throwable) {
                mainHandler.post { runCatching { entry.release() } }
                throw t
            }
        }
    }

    private fun stopSessionSync() {
        val oldSession: Camera2Session?
        val oldEntry: TextureRegistry.SurfaceTextureEntry?
        synchronized(sessionLock) {
            oldSession = session
            oldEntry = textureEntry
            session = null
            textureEntry = null
        }
        oldSession?.stop()
        if (oldEntry != null) {
            mainHandler.post { runCatching { oldEntry.release() } }
        }
    }

    private fun runBg(
        executor: java.util.concurrent.Executor,
        result: MethodChannel.Result,
        block: () -> Any?,
    ) {
        executor.execute {
            try {
                val value = block()
                mainHandler.post { result.success(value) }
            } catch (e: CamError) {
                mainHandler.post { result.error(e.code, e.message, null) }
            } catch (t: Throwable) {
                mainHandler.post { result.error("io_error", t.message ?: t.toString(), null) }
            }
        }
    }

    companion object {
        private const val METHOD_CHANNEL = "app.still/camera"
        private const val EVENT_CHANNEL = "app.still/camera/events"
        private const val PREFS_NAME = "still_camera_prefs"
        private const val KEY_CAMERA_REQUESTED = "camera_requested"
        private const val REQ_CAMERA_PERMISSION = 4201
        private const val REQ_AUDIO_PERMISSION = 4202
    }
}
