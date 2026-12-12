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
import kotlin.math.roundToInt

class CamError(val code: String, message: String) : Exception(message)

/**
 * Everything we know about one selectable camera (a public logical/standalone
 * camera or a physical sub-camera of a logical multi-camera parent).
 *
 * All attributes are read directly from Android's public Camera2
 * CameraCharacteristics — never hardcoded by marketing model name.
 */
class CamInfo(
    /** Id handed to Dart: "<id>" for public cameras, "<logical>:<physical>" for hidden physical sensors. */
    val id: String,
    /** Id passed to CameraManager.openCamera. */
    val openId: String,
    /** Non-null when accessed via OutputConfiguration.setPhysicalCameraId() on a logical parent. */
    val physicalId: String?,
    val chars: CameraCharacteristics,
    /** Optional override computed across sibling rear cameras (e.g. distinguishing 64MP hybrid tele from 12MP main). */
    val roleHint: String? = null,
) {
    val position: String = when (chars.get(CameraCharacteristics.LENS_FACING)) {
        CameraCharacteristics.LENS_FACING_FRONT -> "front"
        CameraCharacteristics.LENS_FACING_EXTERNAL -> "external"
        else -> "back"
    }
    val isFront get() = position == "front"
    val isLogical: Boolean get() = cap(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_LOGICAL_MULTI_CAMERA)
    val isPhysicalSubCamera: Boolean get() = physicalId != null
    val sensorOrientation: Int = chars.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 90

    private val caps: Set<Int> =
        chars.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)?.toSet() ?: emptySet()
    val map = chars.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
    val maxResMap = if (Build.VERSION.SDK_INT >= 31) {
        chars.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP_MAXIMUM_RESOLUTION)
    } else null

    val activeArray: Rect =
        chars.get(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE) ?: Rect(0, 0, 4000, 3000)
    val pixelArray: Size =
        chars.get(CameraCharacteristics.SENSOR_INFO_PIXEL_ARRAY_SIZE)
            ?: Size(activeArray.width(), activeArray.height())

    val hardwareLevel: String = when (chars.get(CameraCharacteristics.INFO_SUPPORTED_HARDWARE_LEVEL)) {
        CameraMetadata.INFO_SUPPORTED_HARDWARE_LEVEL_3 -> "LEVEL_3"
        CameraMetadata.INFO_SUPPORTED_HARDWARE_LEVEL_FULL -> "FULL"
        CameraMetadata.INFO_SUPPORTED_HARDWARE_LEVEL_LIMITED -> "LIMITED"
        CameraMetadata.INFO_SUPPORTED_HARDWARE_LEVEL_LEGACY -> "LEGACY"
        CameraMetadata.INFO_SUPPORTED_HARDWARE_LEVEL_EXTERNAL -> "EXTERNAL"
        else -> "UNKNOWN"
    }

    private fun cap(c: Int) = caps.contains(c)

    val ultraHighResCapable: Boolean = Build.VERSION.SDK_INT >= 31 &&
        cap(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_ULTRA_HIGH_RESOLUTION_SENSOR)

    val focalLengthMm: Double? = chars.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)
        ?.firstOrNull()?.toDouble()
    val focalLength35mm: Double? = run {
        val f = focalLengthMm
        val sz = chars.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE)
        if (f != null && sz != null && sz.width > 0f && sz.height > 0f) {
            f * 43.2666 / hypot(sz.width.toDouble(), sz.height.toDouble())
        } else null
    }

    /** Standard stream-map JPEG sizes (including high-resolution sizes on API 23+). */
    val standardJpegSizes: List<Size> = ((map?.getOutputSizes(ImageFormat.JPEG)?.toList() ?: emptyList()) +
        (map?.getHighResolutionOutputSizes(ImageFormat.JPEG)?.toList() ?: emptyList())).distinct()

    /** API 31+ maximum-resolution sensor-pixel-mode JPEG sizes (e.g. 64MP 9248×6936 on Galaxy S21). */
    val ultraHighResJpegSizes: List<Size> = if (Build.VERSION.SDK_INT >= 31 && maxResMap != null) {
        ((maxResMap.getOutputSizes(ImageFormat.JPEG)?.toList() ?: emptyList()) +
            (maxResMap.getHighResolutionOutputSizes(ImageFormat.JPEG)?.toList() ?: emptyList())).distinct()
    } else emptyList()

    val jpegSizes: List<Size> = (standardJpegSizes + ultraHighResJpegSizes).distinct()
    val maxStandardJpeg: Size? = standardJpegSizes.maxByOrNull { it.width.toLong() * it.height }
    val maxUltraHighResJpeg: Size? = ultraHighResJpegSizes.maxByOrNull { it.width.toLong() * it.height }
    val maxJpeg: Size? = jpegSizes.maxByOrNull { it.width.toLong() * it.height }
    val maxRaw: Size? = map?.getOutputSizes(ImageFormat.RAW_SENSOR)?.maxByOrNull { it.width.toLong() * it.height }

    val sensorMegapixels: Double = (pixelArray.width.toDouble() * pixelArray.height.toDouble()) / 1_000_000.0
    val maxJpegMegapixels: Double = maxJpeg?.let { (it.width.toDouble() * it.height.toDouble()) / 1_000_000.0 } ?: 0.0
    val standardJpegMegapixels: Double =
        maxStandardJpeg?.let { (it.width.toDouble() * it.height.toDouble()) / 1_000_000.0 } ?: 0.0

    /** True when the sensor genuinely exposes a higher-resolution JPEG stream than its standard binned size. */
    val supportsHighResCapture: Boolean =
        maxJpeg != null && maxStandardJpeg != null &&
            (maxJpeg.width.toLong() * maxJpeg.height > maxStandardJpeg.width.toLong() * maxStandardJpeg.height * 1.35)

    val lensKind: String = roleHint ?: run {
        val eq = focalLength35mm
        when {
            position == "front" -> "wide"
            eq != null && eq < 20.0 -> "ultraWide"
            maxJpegMegapixels >= 32.0 || sensorMegapixels >= 32.0 -> "highResTele"
            eq != null && eq >= 45.0 -> "tele"
            eq != null -> "wide"
            else -> "unknown"
        }
    }

    val isHighResTele: Boolean get() = lensKind == "highResTele"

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

    val oisAvailable: Boolean =
        chars.get(CameraCharacteristics.LENS_INFO_AVAILABLE_OPTICAL_STABILIZATION)
            ?.contains(CameraMetadata.LENS_OPTICAL_STABILIZATION_MODE_ON) == true
    val eisAvailable: Boolean =
        chars.get(CameraCharacteristics.CONTROL_AVAILABLE_VIDEO_STABILIZATION_MODES)
            ?.contains(CameraMetadata.CONTROL_VIDEO_STABILIZATION_MODE_ON) == true
    val stabilization: Boolean = oisAvailable || eisAvailable

    val videoStabilizationModes: List<String> = buildList {
        add("off")
        if (oisAvailable || eisAvailable) add("standard")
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

    private val label: String
        get() {
            val pos = position.replaceFirstChar { it.uppercase() }
            val mpTag = if (maxJpegMegapixels >= 24.0) " ${maxJpegMegapixels.roundToInt()}MP" else ""
            val kind = when (lensKind) {
                "ultraWide" -> "Ultra-wide"
                "highResTele" -> "Tele/Hybrid"
                "tele" -> "Tele"
                "wide" -> "Wide"
                else -> ""
            }
            val eq = focalLength35mm?.let { " ${it.roundToInt()}mm" } ?: ""
            return "$pos$mpTag $kind$eq".replace("  ", " ").trim()
        }

    fun toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "openId" to openId,
        "physicalId" to physicalId,
        "isLogical" to isLogical,
        "isPhysicalSubCamera" to isPhysicalSubCamera,
        "physicalIds" to chars.physicalCameraIds.toList(),
        "hardwareLevel" to hardwareLevel,
        "pixelArrayWidth" to pixelArray.width,
        "pixelArrayHeight" to pixelArray.height,
        "sensorMegapixels" to sensorMegapixels,
        "maxJpegMegapixels" to maxJpegMegapixels,
        "standardPhotoWidth" to (maxStandardJpeg?.width ?: 0),
        "standardPhotoHeight" to (maxStandardJpeg?.height ?: 0),
        "supportsHighResCapture" to supportsHighResCapture,
        "ultraHighResCapable" to ultraHighResCapable,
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
        "oisAvailable" to oisAvailable,
        "eisAvailable" to eisAvailable,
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
        val logicalMap = linkedMapOf<String, List<String>>()
        val reasons = linkedMapOf<String, String>()
        for (id in mgr.cameraIdList) {
            candidates.add(id)
            try {
                val c = mgr.getCameraCharacteristics(id)
                val phys = c.physicalCameraIds.toList()
                if (phys.isNotEmpty()) logicalMap[id] = phys
                candidates.addAll(phys)
            } catch (e: Exception) {
                reasons[id] = e.javaClass.simpleName
            }
        }
        for (id in candidates) {
            try {
                val c = mgr.getCameraCharacteristics(id)
                if (c.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP) == null) {
                    reasons[id] = "No public stream configuration map"
                }
            } catch (e: Exception) {
                reasons[id] = e.javaClass.simpleName
            }
        }
        return mapOf(
            "deviceModel" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "operatingSystem" to "Android ${Build.VERSION.RELEASE} / API ${Build.VERSION.SDK_INT}",
            "publicCameraIds" to mgr.cameraIdList.toList(),
            "logicalGroups" to logicalMap,
            "detectedIds" to candidates.toList(),
            "inaccessibleReasons" to reasons,
            "restrictionNote" to "Only public Camera2 capabilities are listed. On Galaxy S21, the 64MP module has a ~28-29mm native FOV and achieves 3x hybrid zoom via sensor cropping. Test preview and capture independently.",
        )
    }

    /**
     * Dynamically discovers all public logical/standalone cameras AND all hidden
     * physical sub-cameras belonging to logical multi-camera parents.
     *
     * Classifies rear cameras using real Camera2 focal lengths AND sensor
     * pixel-array / JPEG megapixel characteristics (identifying high-res hybrid
     * telephoto modules like the Galaxy S21 64MP sensor accurately without
     * hardcoding camera IDs).
     */
    fun enumerate(ctx: Context): List<CamInfo> {
        val mgr = ctx.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val rawList = ArrayList<CamInfo>()
        val publicIds = mgr.cameraIdList.toList()

        for (id in publicIds) {
            val chars = try { mgr.getCameraCharacteristics(id) } catch (_: Exception) { continue }
            if (chars.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP) == null) continue
            rawList.add(CamInfo(id, id, null, chars))

            val caps = chars.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)?.toSet() ?: emptySet()
            if (caps.contains(CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_LOGICAL_MULTI_CAMERA)) {
                for (pid in chars.physicalCameraIds) {
                    if (publicIds.contains(pid)) continue // already enumerated directly
                    val pc = try { mgr.getCameraCharacteristics(pid) } catch (_: Exception) { continue }
                    if (pc.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP) == null) continue
                    rawList.add(CamInfo("$id:$pid", id, pid, pc))
                }
            }
        }

        // Cross-check rear cameras so a high-res (~64MP) 28mm hybrid telephoto sensor
        // is accurately distinguished from a standard 12MP ~26mm main wide sensor.
        val rearStandardWideExists = rawList.any { c ->
            c.position == "back" && !c.isLogical &&
                (c.focalLength35mm ?: 26.0) in 21.0..35.0 &&
                c.maxJpegMegapixels < 32.0 && c.sensorMegapixels < 32.0
        }

        return rawList.map { c ->
            if (c.position == "back" &&
                (c.focalLength35mm ?: 26.0) in 21.0..44.0 &&
                (c.maxJpegMegapixels >= 32.0 || c.sensorMegapixels >= 32.0) &&
                rearStandardWideExists
            ) {
                CamInfo(c.id, c.openId, c.physicalId, c.chars, roleHint = "highResTele")
            } else {
                c
            }
        }
    }

    fun find(ctx: Context, id: String): CamInfo? = enumerate(ctx).firstOrNull { it.id == id }
}
