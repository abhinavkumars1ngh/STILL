# STILL. Architecture

## High-Level Design

STILL. separates **real-time camera hardware & GPU preview** (native Swift & Kotlin) from **colour science, recipe management, full-resolution framing, storage, and UI** (Flutter/Dart). Full-resolution camera buffers never cross the Dart UI thread.

```
┌──────────────────────────────────────────────────────────────────────┐
│ Flutter UI (Portrait-optimised, Matte Black #121210 / Amber #D8AD72) │
│  CameraScreen · RecipeStudio · FrameStudio · FilmRoll · Settings     │
└───────────────────────────────┬──────────────────────────────────────┘
                                │ ChangeNotifier
┌───────────────────────────────▼──────────────────────────────────────┐
│ CameraController (lib/core/camera/capture_controller.dart)           │
│  • Lifecycle, lens switching, manual controls, thermal adaptation    │
│  • Serialized background Isolate queue for full-res processing       │
│  • Non-destructive reprocessing from retained originals              │
└──────────┬───────────────────────────────────────────┬───────────────┘
           │ MethodChannel / EventChannel              │ Isolate.run
┌──────────▼───────────────────────┐   ┌───────────────▼───────────────┐
│ Native Camera Modules            │   │ Colour & Frame Engine (Dart)  │
│  iOS (Swift):                    │   │  • ColorPipeline → 33³ LUT    │
│   AVFoundation + CoreImage/Metal │   │    (linear Rec.709 + OKLCH)   │
│   ImageIO + PhotoKit (addOnly)   │   │  • PixelPipeline (trilinear   │
│  Android (Kotlin):               │   │    LUT, vignette, clarity,    │
│   Camera2 + OpenGL ES 3.0 3D LUT │   │    halation, bloom, sharpen,  │
│   DngCreator + MediaStore        │   │    luminance-weighted grain)  │
│  → FlutterTexture (upright GPU)  │   │  • FrameRenderer (full-res    │
│  → ~10 Hz luma analysis events   │   │    vector typography + glow)  │
└──────────────────────────────────┘   └───────────────────────────────┘
```

## Module Layout

| Directory | Responsibility |
|---|---|
| `lib/core/color/` | Linear Rec.709 & OKLab math (`color_math.dart`), Fritsch–Carlson monotone cubic curves (`tone_curve.dart`), 33³ `Lut3D` (`lut3d.dart`), `.cube` parser/serialiser (`cube_parser.dart`), local LUT manager (`lut_manager.dart`). |
| `lib/core/film/` | `FilmProfile`, 27-profile `ProfileCatalog` across 4 collections, versioned `FilmRecipe`, `ColorPipeline` LUT baker, `PixelPipeline` isolate processor, 7 `AspectOption` crop geometries. |
| `lib/core/frame/` | `FrameSettings`, `DateStampFormatter`, full-resolution non-cropping `FrameLayout` and `FrameRenderer` for all 6 border styles. |
| `lib/core/camera/` | Typed `NativeCameraBridge`, `CameraLensInfo` / `DeviceCameraCapabilities`, `CameraEvent` stream, `FrameAnalyzer` (histogram, zebra, Sobel focus peaking), `CameraController`. |
| `lib/core/metadata/` | `CaptureMetadata` and honest `MetaFormat` formatters. |
| `lib/core/storage/` | Local JSON persistence for `RecipeStore` (with C1–C7 slots), `FilmRollStore` (with 24/36-exp virtual rolls), and `SettingsStore`. |
| `lib/ui/` | Theme (`still_theme.dart`), viewfinder overlays, collapsible manual controls, Camera, Recipe Studio, Frame Studio, Film Roll & Detail, Settings. |
| `ios/Runner/` | `CameraPlugin.swift`, `CameraSession.swift`, `Capabilities.swift`, `LutRenderer.swift`, `PhotoCapture.swift`, `ImageCodec.swift`, `PhotoLibrary.swift`, `MotionMonitor.swift`. |
| `android/app/src/main/kotlin/app/still/still/` | `CameraPlugin.kt`, `Camera2Session.kt`, `CameraCapabilities.kt`, `GlPreviewRenderer.kt`, `ImageIO.kt`, `DeviceSensors.kt`. |

## Live Preview vs Full-Resolution Parity

Both the live GPU preview (`LutRenderer.swift` via `CIColorCubeWithColorSpace` on Metal, `GlPreviewRenderer.kt` via OpenGL ES 3.0 `GL_TEXTURE_3D`) and the full-resolution isolate processor (`PixelPipeline`) consume the **exact same 33³ sRGB 3D LUT** and the **exact same smoothstep radial vignette equation** documented in `docs/NATIVE_CONTRACT.md`. Full-resolution spatial effects (luminance-dependent grain, physically inspired red halation, highlight bloom, local clarity, luminance sharpening) run off the UI thread after capture so the live viewfinder stays responsive on older hardware like the iPhone SE 2020.
