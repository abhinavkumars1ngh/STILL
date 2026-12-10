# Camera Hardware Compatibility Matrix & Verification Status

STILL. queries physical camera characteristics at runtime (`AVCaptureDevice` on iOS, `CameraCharacteristics` on Android) and **disables or hides unsupported controls** rather than simulating them dishonestly.

## Target Hardware Matrix

| Capability | iPhone SE (2020, A13, iOS 17+) | Samsung Galaxy S21 (Android 10+/API 29+) | Unsupported Device Fallback |
|---|---|---|---|
| **Rear Lenses** | Single 12 MP Wide (~28mm eq., `f/1.8` fixed) | Ultra-Wide, Wide, Tele (logical multi-cam physical IDs exposed where vendor allows) | Single primary rear lens |
| **Front Camera** | 7 MP (`f/2.2` fixed) | 10 MP (`f/2.2` fixed) | Front switch hidden if absent |
| **Aperture Display** | Honest read-only `f/1.8 FIX` | Honest read-only fixed aperture per lens | Omitted when not reported |
| **Manual ISO & Shutter** | Supported via `setExposureModeCustom` | Supported when `REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR` | Hidden; EV bias remains available |
| **Manual Focus** | Supported via `setFocusModeLocked(lensPosition:)` | Supported when `minimumFocusDistance > 0` | Hidden; tap-to-focus remains available |
| **Manual WB (Kelvin + Tint)** | Supported via `deviceWhiteBalanceGains(for:)` | Supported via `COLOR_CORRECTION_GAINS` when `MANUAL_POST_PROCESSING` | Hidden; AWB used |
| **Bayer RAW (DNG)** | Supported on rear wide via `AVCapturePhotoOutput` (`availableRawPhotoPixelFormatTypes`) | Supported when `REQUEST_AVAILABLE_CAPABILITIES_RAW` via `DngCreator` | Honest fallback to max-res JPEG/HEIF with explicit banner & metadata note |
| **HEIF Capture** | Supported natively (`AVVideoCodecType.hevc`) | Advertised only when natively supported; otherwise JPEG | Falls back cleanly to JPEG |
| **GPU Preview** | Core Image + Metal (`CIColorCubeWithColorSpace`) | OpenGL ES 3.0 (`GL_TEXTURE_3D`) | Adaptive preview resolution (`high` / `balanced` / `low`) |
| **Photo Library Export** | PhotoKit `addOnly` (`NSPhotoLibraryAddUsageDescription`) | `MediaStore` `Pictures/STILL.` (`IS_PENDING`, no storage permission on API 29+) | Saved locally in Film Roll; share sheet always works |

## Verification Distinction (Build/Automated vs Physical Hardware)

- **Verified in this environment (automated & build checks):**
  - `flutter analyze lib/` — 0 errors, 0 warnings, 0 infos.
  - `flutter test` — 16 automated unit & reference-image regression tests (colour math, monotone curves, `.cube` LUT parser, 27-profile distinctness & monochrome verification, deterministic `PixelPipeline` regression, recipe JSON schema, EXIF metadata formatting, 3 date-stamp formats, 7 aspect ratio crops, 6 non-cropping frame layouts, histogram/zebra/peaking analyser).
  - `flutter build ios --no-codesign --debug` — Swift native module & Xcode workspace compile cleanly.
  - `flutter build apk --debug` / `--release` — Kotlin native module & Android APK compile and package cleanly.
- **Requires physical device testing (not attached during automated build):**
  - Live 30 FPS camera preview benchmarks & thermal soak on iPhone SE 2020 and Samsung Galaxy S21.
  - Physical Bayer DNG capture inspection in Lightroom / Darktable.
  - Physical hardware shutter sound, haptics, flash firing, and PhotoKit / MediaStore gallery export.
