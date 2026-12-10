# STILL. native camera contract

MethodChannel `app.still/camera`, EventChannel `app.still/camera/events`.
Both platforms implement **exactly** this. All numbers are doubles unless noted `int`.
Unsupported hardware features must be reported as unsupported in `getCapabilities`
(never simulated). Errors: `FlutterError(code, message)`; codes: `permission_denied`,
`no_camera`, `capture_failed`, `storage_full`, `unsupported`, `io_error`, `invalid_args`.

Coordinate/orientation conventions
* The preview texture is delivered **upright for a portrait-held device** (sensor rotation already
  applied). Front camera preview is mirrored (selfie mirror). Dart crops for aspect ratio.
* Normalised preview coordinates: (0,0) top-left, (1,1) bottom-right of the upright preview.
* Still capture files keep standard EXIF orientation. The native layer samples device orientation
  (accelerometer) at shutter time and writes it as the capture orientation.
* Image pipelines live on native background queues. No full-res buffers ever cross to Dart except
  via files.

## Methods

| method | args | returns |
|---|---|---|
| `getPermissionStatus` | – | `{camera: 'granted'\|'denied'\|'restricted'\|'notDetermined', photoAdd: same}` |
| `requestPermission` | – | same map (requests camera; on iOS also photo add-only) |
| `openSettings` | – | null |
| `getCapabilities` | – | `{platform:'ios'\|'android', cameras:[Camera...]}` |
| `start` | `{cameraId:String, quality:'high'\|'balanced'\|'low'}` | `{textureId:int, width:int, height:int}` (upright preview size) |
| `stop` | – | null (releases camera + GL/GPU resources, safe to call repeatedly) |
| `setLut` | `{size:int(33), data:Uint8List, vignette:double 0..1, vignetteFeather:double 0..1, enabled:bool}` | null |
| `setControls` | see below | `{applied:{...echo of what hardware accepted}}` |
| `tapToFocus` | `{x,y, lock:bool}` | null |
| `setAeAfLock` | `{lock:bool}` | null |
| `capture` | `{dir:String, format:'jpeg'\|'heif', raw:bool, flash:'off'\|'on'\|'auto', mirrorFront:bool, quality:double 0..1}` | CaptureResult |
| `decodeUpright` | `{path:String, maxDimension:int?}` | `{rawPath:String, width:int, height:int}` RGBA8888 (non-premultiplied, sRGB) written to a temp file, EXIF orientation applied physically |
| `encodeImage` | `{rawPath, width, height, format:'jpeg'\|'heif', quality:double, exifSourcePath:String?, outPath, software:String}` | `{path}`; copies EXIF/TIFF/Exif-IFD from source (orientation reset to 1, pixel dimensions updated, Software set); sRGB ICC |
| `saveToLibrary` | `{path, mime:String, rawDngPath:String?, album:String}` | `{ok:bool, id:String?}` (iOS PhotoKit addOnly; Android MediaStore Pictures/STILL.; DNG saved as separate MediaStore/PhotoKit item) |
| `playShutterSound` | – | null |
| `getDeviceStatus` | – | `{thermal:'nominal'\|'fair'\|'serious'\|'critical', freeBytes:int, lowPower:bool}` |

### Camera
`{id, position:'back'|'front'|'external', label, lensKind:'wide'|'ultraWide'|'tele'|'unknown',
 focalLengthMm:double?, focalLength35mm:double?, aperture:double? (fixed physical value or null),
 minIso, maxIso, minExposureNs:int, maxExposureNs:int, exposureBiasMin, exposureBiasMax, exposureBiasStep (EV),
 manualExposure:bool, manualFocus:bool, minFocusDistanceM:double? (closest focus; null if fixed),
 manualWhiteBalance:bool, kelvinMin, kelvinMax, flash:bool, raw:bool, heif:bool,
 maxPhotoWidth:int, maxPhotoHeight:int, zoomMax:double, stabilization:bool}`

### setControls (all optional keys; omitted = unchanged)
`{exposureMode:'auto'|'manual', iso, exposureNs:int, exposureBias:EV,
  focusMode:'auto'|'manual', focusDistance:0..1 (0 = closest, 1 = infinity),
  wbMode:'auto'|'manual', kelvin, tint:-100..100, zoom}`

### CaptureResult
`{originalPath, rawPath:String? (DNG), width:int, height:int, format:'jpeg'|'heif', rawFallbackReason:String?,
  meta:{iso:double?, exposureSeconds:double?, focalLengthMm:double?, focalLength35mm:double?, aperture:double?,
  exposureBias:double?, whiteBalanceKelvin:double?, flashFired:bool, lens:String?, make:String, model:String,
  software:String, camera:'back'|'front', dateTimeOriginal:String ISO-8601 local with offset, exifOrientation:int,
  mirrored:bool}}`
Fully-processed camera output (the platform's best-quality JPEG/HEIF at max native resolution) is the
`originalPath`. If `raw:true` but unsupported, return no `rawPath` and fill `rawFallbackReason`.

## Events (EventChannel stream of Maps with `type`)
* `analysis` — `{type, width:int, height:int, luma:Uint8List}` ~10 Hz, ≤ 160×213 upright luma (Y) of the preview frame.
* `exposure` — `{type, iso, exposureSeconds, aperture?, lensPosition:0..1 (0 near), kelvin?}` ~4 Hz live values.
* `level` — `{type, roll:deg, pitch:deg}` ~20 Hz; roll 0 when held upright portrait & level.
* `orientation` — `{type, degrees:0|90|180|270}` clockwise rotation the UI icons need to counter device rotation.
* `focus` — `{type, state:'searching'|'focused'|'failed'|'locked'}`.
* `state` — `{type, state:'running'|'interrupted'|'stopped'|'error', message?}`.
* `thermal` — `{type, state}`.

## Preview pipeline
Camera → GPU (CoreImage/Metal on iOS, OpenGL ES 3 on Android) → apply 3D LUT (trilinear, `size`³ texels,
RGBA8, index = r + g*size + b*size², input/output display-referred sRGB) → optional vignette →
Flutter texture. Preview size is capped by `quality` (high ≤1280×960, balanced ≤960×720, low ≤640×480).
Analysis, histogram and still capture never wait on the preview.

## Vignette formula (must match Dart full-res pipeline exactly)
On the full uncropped preview frame, with x,y ∈ [-1,1] (x = (u-0.5)*2, y = (v-0.5)*2, u,v∈[0,1] image coords):
`r = sqrt(x*x + y*y) / sqrt(2)`  (corner = 1)
`edge0 = 0.9 * (1 - vignetteFeather)`
`t = clamp((r - edge0) / (1 - edge0), 0, 1)`; `s = t*t*(3-2t)` (smoothstep)
`gain = 1 - vignette * s` ; output rgb = lutRgb * gain (applied AFTER LUT, on encoded sRGB values).
LUT sampling: texel centres, i.e. coordinate = (value*(size-1) + 0.5)/size per axis; trilinear.
