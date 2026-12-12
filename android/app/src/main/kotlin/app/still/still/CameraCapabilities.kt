package app.still.still

import android.content.Context
import android.graphics.ImageFormat
import android.graphics.Rect
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CameraMetadata
import android.media.MediaRecorder
import android.os.Build
import android.util.Size
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

class CamError(val code: String, message: String) : Exception(message)

/** Everything we know about one selectable camera (a logical camera or one physical lens of a logical camera). */
class CamInfo(
    /** Id handed to Dart. "<id>" for a camera in getCameraIdList, "<logical>:<physical>" for a hidden physical lens. */
    val id: String,
    /** Id passed to CameraManager.openCamera. */
    val openId: String,
    val physicalId: String?,
    val chars: CameraCharacteristics,
) {
    val position: String = when (chars.get(CameraCharacteristics.LENS_FACING)) {
        CameraCharacteristics.LENS_FACING_FRONT -> "front"
        CameraCharacteristics.LENS_FACING_EXTERNAL -> "external"
        else -> "back"
    }
    val isFront get() = position == "front"
    val sensorOrientation: Int = chars.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 90
    private val caps: Set<Int> =
        chars.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)?.toSet() ?: emptySet()
    val map = chars.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
    val activeArray: Rect = chars.get(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE) ?: Rect(0, 0, 4000, 3000)

    private fun cap(c: Int) = caps.contains(c)

    val focalLengthMm: Double? = chars.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)
        ?.firstOrNull()?.toDouble()
    val focalLength35mm: Double? = run {
        val f = focalLengthMm
        val sz = chars.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE)
        if (f != null && sz != null && sz.width > 0f && sz.height > 0f) {
            f * 43.2666 / hypot(sz.width.toDouble(), sz.height.toDouble())
        } else null
    }
    val lensKind: String = run {
        val eq = focalLength35mm
        when {
            eq == null -> "unknown"
            eq < 20.0 -> "ultraWide"
            eq >= 50.0 -> "tele"
            else -> "wide"
        }
    }

    /** Fixed aperture only if the lens advertises exactly one f-number. */
    val aperture: Double? = chars.get(CameraCharacteristics.LENS_INFO_AVAILABLE_APERTURES)
        ?.takeIf { it.size == 1 }?.get(0)?.toDouble()

    val isoRange = chars.get(CameraCharacteristics.SENSOR_INFO_SENSITIVITY_RANGE)
    val exposureRange = chars.get(CameraCharacteristics.SENSOR_INFO_EXPOSURE_TIME_RANGE)
    val manualExposure: Boolean = cap(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR) &&
        isoRange != null && exposureRange != null &&
        (chars.get(CameraCharacteristics.CONTROL_AE_AVAILABLE_MODES)?.contains(CameraMetadata.CONTROL_AE_MODE_OFF) ?: true)

    /** Closest focus in diopters (0 = fixed focus). */
    val minFocusDiopters: Float = chars.get(CameraCharacteristics.LENS_INFO_MINIMUM_FOCUS_DISTANCE) ?: 0f
    val manualFocus: Boolean = cap(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR) && minFocusDiopters > 0f &&
        (chars.get(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES)?.contains(CameraMetadata.CONTROL_AF_MODE_OFF) ?: true)

    /**
     * Manual white balance needs AWB off and direct colour-correction gains, which Camera2 guarantees only with
     * MANUAL_POST_PROCESSING.
     */
    val manualWhiteBalance: Boolean = cap(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_POST_PROCESSING) &&
        (chars.get(CameraCharacteristics.CONTROL_AWB_AVAILABLE_MODES)?.contains(CameraMetadata.CONTROL_AWB_MODE_OFF) ?: false)

    val flash: Boolean = chars.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
    val raw: Boolean = cap(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_RAW) &&
        (map?.getOutputSizes(ImageFormat.RAW_SENSOR)?.isNotEmpty() == true)
    val heif: Boolean = false // HEIC output via Camera2 is not offered by STILL.; reported honestly as unsupported.

    val biasStep: Double = chars.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_STEP)?.toDouble() ?: 0.0
    val biasRange = chars.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_RANGE)

    val zoomMax: Double = if (Build.VERSION.SDK_INT >= 30) {
        chars.get(CameraCharacteristics.CONTROL_ZOOM_RATIO_RANGE)?.upper?.toDouble() ?: 1.0
    } else {
        chars.get(CameraCharacteristics.SCALER_AVAILABLE_MAX_DIGITAL_ZOOM)?.toDouble() ?: 1.0
    }
    val zoomMin: Double = if (Build.VERSION.SDK_INT >= 30) {
        chars.get(CameraCharacteristics.CONTROL_ZOOM_RATIO_RANGE)?.lower?.toDouble() ?: 1.0
    } else 1.0

    val stabilization: Boolean =
        chars.get(CameraCharacteristics.LENS_INFO_AVAILABLE_OPTICAL_STABILIZATION)
            ?.contains(CameraMetadata.LENS_OPTICAL_STABILIZATION_MODE_ON) == true ||
            chars.get(CameraCharacteristics.CONTROL_AVAILABLE_VIDEO_STABILIZATION_MODES)
                ?.contains(CameraMetadata.CONTROL_VIDEO_STABILIZATION_MODE_ON) == true

    val videoStabilizationModes: List<String> = buildList {
        add("off")
        val ois = chars.get(CameraCharacteristics.LENS_INFO_AVAILABLE_OPTICAL_STABILIZATION)
            ?.contains(CameraMetadata.LENS_OPTICAL_STABILIZATION_MODE_ON) == true
        val eis = chars.get(CameraCharacteristics.CONTROL_AVAILABLE_VIDEO_STABILIZATION_MODES)
            ?.contains(CameraMetadata.CONTROL_VIDEO_STABILIZATION_MODE_ON) == true
        if (ois || eis) add("standard")
    }

    val videoModes: List<Map<String, Any>> = buildList {
        val sizes = map?.getOutputSizes(MediaRecorder::class.java)?.toList() ?: emptyList()
        val aeRanges = chars.get(CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES)?.toList() ?: emptyList()
        val maxAeFps = aeRanges.maxOfOrNull { it.upper } ?: 30
        val targets = listOf(
            Triple("720p", 1280, 720),
            Triple("1080p", 1920, 1080),
            Triple("4K", 3840, 2160),
        )
        val candidates = listOf(24, 25, 30, 60)
        for ((label, tw, th) in targets) {
            val match = sizes.firstOrNull { sz ->
                max(sz.width, sz.height) >= tw && min(sz.width, sz.height) >= th
            } ?: continue
            val minDurNs = try {
                map?.getOutputMinFrameDuration(MediaRecorder::class.java, match) ?: 0L
            } catch (_: Throwable) { 0L }
            val maxSizeFps = if (minDurNs > 0L) (1_000_000_000.0 / minDurNs).toInt() else maxAeFps
            val capFps = min(maxSizeFps, maxAeFps)
            val fpsList = candidates.filter { it <= capFps + 1 }
            if (fpsList.isNotEmpty()) {
                add(mapOf("label" to label, "width" to tw, "height" to th, "fps" to fpsList))
            }
        }
    }

    val jpegSizes: List<Size> = ((map?.getOutputSizes(ImageFormat.JPEG)?.toList() ?: emptyList()) +
        (map?.getHighResolutionOutputSizes(ImageFormat.JPEG)?.toList() ?: emptyList())).distinct()
    val maxJpeg: Size? = jpegSizes.maxByOrNull { it.width.toLong() * it.height }
    val maxRaw: Size? = map?.getOutputSizes(ImageFormat.RAW_SENSOR)?.maxByOrNull { it.width.toLong() * it.height }

    private val label: String
        get() {
            val pos = position.replaceFirstChar { it.uppercase() }
            val kind = when (lensKind) {
                "ultraWide" -> "Ultra-wide"; "tele" -> "Tele"; "wide" -> "Wide"; else -> ""
            }
            val eq = focalLength35mm?.let { " ${it.toInt()}mm" } ?: ""
            return "$pos $kind$eq".replace("  ", " ").trim()
        }

    fun toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "openId" to openId,
        "physicalId" to physicalId,
        "isLogical" to cap(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_LOGICAL_MULTI_CAMERA),
        "physicalIds" to chars.physicalCameraIds.toList(),
        "resolutions" to jpegSizes.map { "${it.width}×${it.height}" },
        "accessStatus" to "Detected; preview and capture not yet verified",
        "sensorWidthMm" to chars.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE)?.width,
        "sensorHeightMm" to chars.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE)?.height,
        "position" to position,
        "label" to label,
        "lensKind" to lensKind,
        "focalLengthMm" to focalLengthMm,
        "focalLength35mm" to focalLength35mm,
        "aperture" to aperture,
        "minIso" to (isoRange?.lower?.toDouble() ?: 0.0),
        "maxIso" to (isoRange?.upper?.toDouble() ?: 0.0),
        "minExposureNs" to (exposureRange?.lower ?: 0L),
        "maxExposureNs" to (exposureRange?.upper ?: 0L),
        "exposureBiasMin" to ((biasRange?.lower ?: 0) * biasStep),
        "exposureBiasMax" to ((biasRange?.upper ?: 0) * biasStep),
        "exposureBiasStep" to biasStep,
        "manualExposure" to manualExposure,
        "manualFocus" to manualFocus,
        "minFocusDistanceM" to (if (minFocusDiopters > 0f) 1.0 / minFocusDiopters else null),
        "manualWhiteBalance" to manualWhiteBalance,
        "kelvinMin" to 2000.0,
        "kelvinMax" to 10000.0,
        "flash" to flash,
        "torch" to flash,
        "raw" to raw,
        "heif" to heif,
        "maxPhotoWidth" to (maxJpeg?.width ?: 0),
        "maxPhotoHeight" to (maxJpeg?.height ?: 0),
        "zoomMin" to zoomMin,
        "zoomMax" to zoomMax,
        "stabilization" to stabilization,
        "videoModes" to videoModes,
        "videoStabilizationModes" to videoStabilizationModes,
        "videoCodecs" to listOf("h264", "hevc"),
    )
}

object CameraCapabilities {
    fun diagnostics(ctx: Context): Map<String, Any?> {
        val mgr = ctx.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val candidates = linkedSetOf<String>()
        val reasons = linkedMapOf<String, String>()
        for (id in mgr.cameraIdList) {
            candidates.add(id)
            try {
                val c = mgr.getCameraCharacteristics(id)
                candidates.addAll(c.physicalCameraIds)
            } catch (e: Exception) { reasons[id] = e.javaClass.simpleName }
        }
        for (id in candidates) {
            try {
                val c = mgr.getCameraCharacteristics(id)
                if (c.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP) == null)
                    reasons[id] = "No public stream configuration map"
            } catch (e: Exception) { reasons[id] = e.javaClass.simpleName }
        }
        return mapOf("deviceModel" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "operatingSystem" to "Android ${Build.VERSION.RELEASE} / API ${Build.VERSION.SDK_INT}",
            "publicCameraIds" to mgr.cameraIdList.toList(), "detectedIds" to candidates.toList(),
            "inaccessibleReasons" to reasons,
            "restrictionNote" to "Only public Camera2 capabilities are listed. Samsung may restrict modules. A 3× hybrid label does not establish a 3× optical lens. Test preview and still capture independently.")
    }

    fun enumerate(ctx: Context): List<CamInfo> {
        val mgr = ctx.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val out = ArrayList<CamInfo>()
        val ids = mgr.cameraIdList.toList()
        for (id in ids) {
            val chars = try { mgr.getCameraCharacteristics(id) } catch (e: Exception) { continue }
            // Only cameras that can produce still output through the stream map.
            if (chars.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP) == null) continue
            val main = CamInfo(id, id, null, chars)
            out.add(main)
            val caps = chars.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)?.toSet() ?: emptySet()
            if (caps.contains(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_LOGICAL_MULTI_CAMERA)) {
                for (pid in chars.physicalCameraIds) {
                    if (ids.contains(pid)) continue // already listed on its own
                    val pc = try { mgr.getCameraCharacteristics(pid) } catch (e: Exception) { continue }
                    if (pc.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP) == null) continue
                    val info = CamInfo("$id:$pid", id, pid, pc)
                    out.add(info)
                }
            }
        }
        return out
    }

    fun find(ctx: Context, id: String): CamInfo? = enumerate(ctx).firstOrNull { it.id == id }
}
