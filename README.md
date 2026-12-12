<p align="center">
  <img src="assets/icon/still_icon_readme.png" width="144" height="144" alt="STILL. App Icon" />
</p>

<h1 align="center">STILL.</h1>
<p align="center"><strong>A moment, as you remember it.</strong></p>
<p align="center">
  A free, offline, privacy-first digital film camera for <strong>iOS 17+</strong> and <strong>Android 10+</strong>.<br/>
  Native AVFoundation/Metal &amp; Camera2/OpenGL ES 3.0 · 191 Heritage Cameras · 126 Film Stocks · Film Video · Pro Photo &amp; Pro Video · Bayer RAW DNG
</p>

<p align="center">
  <a href="https://github.com/abhinavkumars1ngh/STILL/releases/latest">
    <img src="https://img.shields.io/badge/Release-v1.6.0-D8AD72?style=for-the-badge&logo=github&logoColor=121210" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/iOS-17%2B-121210?style=for-the-badge&logo=apple&logoColor=EAE6DC" alt="iOS 17+" />
  <img src="https://img.shields.io/badge/Android-10%2B%20(API%2029)-121210?style=for-the-badge&logo=android&logoColor=EAE6DC" alt="Android 10+" />
  <img src="https://img.shields.io/badge/100%25%20Offline-Zero%20Tracking-242422?style=for-the-badge" alt="100% Offline" />
</p>

<p align="center">
  <a href="#-downloads">Downloads</a> •
  <a href="#-philosophy--highlights">Highlights</a> •
  <a href="#-27-built-in-film-profiles">Film Profiles</a> •
  <a href="#-signature-borders--date-back">Borders &amp; Date Back</a> •
  <a href="#-professional-controls">Controls</a> •
  <a href="#-architecture">Architecture</a> •
  <a href="#-build-from-source">Build from Source</a>
</p>

---

## 📥 Downloads

| Platform | Package | Direct Link | Notes |
|---|---|---|---|
| **Android (10+ / API 29+)** | Release APK | [**Download STILL-v1.6.0-android.apk**](https://github.com/abhinavkumars1ngh/STILL/releases/download/v1.6.0/STILL-v1.6.0-android.apk) | Ready to install directly on Android devices (e.g. Samsung Galaxy S21 — full 3-camera Camera2 + 64MP Hi-Res support). |
| **iOS (17+)** | Unsigned IPA | [**Download STILL-v1.6.0-ios-unsigned.ipa**](https://github.com/abhinavkumars1ngh/STILL/releases/download/v1.6.0/STILL-v1.6.0-ios-unsigned.ipa) | Sideload with AltStore / SideStore / Sideloadly, or deploy directly from Xcode with a free Apple ID. |
| **All Releases** | Release Notes & Checksums | [**View GitHub Releases**](https://github.com/abhinavkumars1ngh/STILL/releases) | Full release history and binary assets. |

---

## 📷 Philosophy & Highlights

STILL. is built as a genuine **photographic instrument**, not a filter app or generic camera wrapper. Compose through a live GPU-graded viewfinder, press the shutter, and receive a full-resolution processed photograph with authentic EXIF metadata — completely offline.

- **Real Native Camera Pipelines** — Swift (`AVFoundation` + `CoreImage`/Metal + `ImageIO` + `PhotoKit` add-only) on iOS and Kotlin (`Camera2` + OpenGL ES 3.0 `GL_TEXTURE_3D` + `DngCreator` + `MediaStore`) on Android. Never screenshots the preview.
- **Preview ↔ Full-Res Colour Parity** — Live GPU preview and full-resolution background-isolate capture share the exact same 33³ sRGB 3D LUT and radial vignette math.
- **Optimised for Older Hardware** — Specifically tuned for the **iPhone SE (2020, A13)** and **Samsung Galaxy S21** with adaptive preview quality, thermal-state throttling, and bounded memory.
- **GPU-Graded Film Video & Selective Camera Support** — Native Metal/AVAssetWriter (iOS) and OpenGL ES 3.0/MediaCodec (Android) MP4 recording with synchronised AAC audio that applies the exact same 3D LUT + vignette pipeline to the exported video. Enabled authentically for 39 verified video-capable digital cameras, with an explicit *Creative Video Simulation* toggle for stills-only & analogue bodies.
- **Everyday EV Controls & Pro Photo / Pro Video Modes** — Real hardware EV compensation (`-2 EV..+2 EV` clamped to sensor range), tap-to-focus, AE/AF lock, flash/torch, and zoom right in Film Photo & Film Video modes; full Pro Photo & Pro Video modes with manual ISO, shutter speed (+ 180° shutter guide), manual focus, WB presets + Kelvin/tint, resolution/FPS matrix, codec, stabilisation, and live audio dB meter.
- **191 Heritage Camera Profiles across 16 Manufacturers** — Explore Hasselblad (including the focal-plane **Hasselblad 205FCC**), Leica, Fujifilm, Mamiya, Pentax, Contax, Yashica, Nikon, Canon, Olympus, Rolleiflex & Rollei, Ricoh, Polaroid, Kodak, Lomography, and Large Format bodies across 13 curated collections. See [CAMERA_PROVENANCE.md](docs/heritage/CAMERA_PROVENANCE.md).
- **17 Curated Iconic Kits** — One-tap camera + reference lens + compatible film + authentic gate format + border pairings (*The Editorial*, *The Fashion Portrait*, *The Street Photographer*, *The Cinematic Traveller*, *The Square Documentary*, *The Grand Landscape*, and more), plus saveable custom kits.
- **Authentic Photographic Formats & Optional Viewfinder Guides** — Supports 35mm `3:2`, Half-Frame `24×18`, Medium Format `6×4.5` / `6×6` / `6×7` / `6×8` / `6×9` / `6×12`, XPan `65:24`, Large Format `4×5` / `8×10`, and Polaroid/Instax proportions, with subtle optional rangefinder framelines and medium-format ground-glass guides.
- **Actual Camera Photographs & Silhouettes** — Bundled offline photographs for the core 21 models (tap to enlarge with credit) and original vector silhouettes with historical provenance for the expanded heritage catalogue.
- **Real-photo Look Previews** — Bundled offline landscape photograph graded with the capture colour and effects pipeline in camera, film, and recipe previews. Hold a thumbnail to compare the original; tune recipes against a larger photo preview. Border Studio also uses the real photograph. These previews illustrate STILL rendering, not photos shot with the named camera models.
- **Zero Cloud, Zero Subscriptions, Zero Compromise** — Free forever, works in Airplane Mode, no accounts, no ads, no analytics, no GPS permission requested.
- **Integrated Film Roll Gallery** — Chronological roll, recipe filtering, favourites, before/after comparison, non-destructive recipe & border reprocessing from retained originals, and an optional 24- or 36-exposure virtual film roll mode.

---

## 🎞️ 27 Built-in Film Profiles

Every profile is an original mathematical colour-science configuration (linear Rec.709 matrix, highlight shoulder roll-off, monotone cubic RGB curves, OKLCH selective hue bands, skin-tone protection, split-toning, grain, halation, bloom, clarity, and vignette). Expand any collection below to explore:

<details>
<summary><strong>Collection A — Japanese Film (8 profiles)</strong> · <em>Inspired by documentary &amp; slide-film colour aesthetics</em></summary>

| Profile | Dial Name | Character |
|---|---|---|
| **Documentary Chrome** | `CHROME` | Muted, dense colour with deep shadows and cool-leaning blues. |
| **Nostalgia Negative** | `NOSTALGIA` | Classic colour-negative palette with teal shadows and warm highlights. |
| **Amber Nostalgia** | `AMBER` | Warm amber highlights, softened shadows, rounded gentle colour. |
| **Cinema Soft** | `CINEMA` | Low contrast, subdued saturation, motion-picture teal-green shadows. |
| **Everyday Balanced** | `BALANCED` | Faithful, clean daylight colour with modest contrast. |
| **Vivid Landscape** | `VIVID` | Rich saturation, deep blues and emerald greens with firm contrast. |
| **Soft Portrait** | `SOFT` | Gentle contrast, luminous pastels and strong skin-tone protection. |
| **Expressive Mono** | `MONO` | Smooth, detailed black-and-white with a subtle yellow-filter response. |

</details>

<details>
<summary><strong>Collection B — German Optics (5 profiles)</strong> · <em>Inspired by rangefinder contrast &amp; colour separation</em></summary>

| Profile | Dial Name | Character |
|---|---|---|
| **Standard Rich** | `STANDARD` | Rich, balanced colour with confident micro-contrast. |
| **Vivid Contrast** | `VIVID-DE` | Strong colour separation and punchy tonal response. |
| **Street Depth** | `STREET` | Deep shadows, restrained highlights, documentary restraint. |
| **Monochrome Detail** | `MONOCHROME` | Crisp, high-acuity black-and-white with strong micro-contrast. |
| **Soft Warm** | `SOFT-DE` | Gentle contrast and warm, flattering skin tones. |

</details>

<details>
<summary><strong>Collection C — Nordic Colour (5 profiles)</strong> · <em>Inspired by natural-colour tonal reproduction</em></summary>

| Profile | Dial Name | Character |
|---|---|---|
| **Natural** | `NATURAL` | Realistic colour and restrained, lifelike saturation. |
| **Nordic Portrait** | `PORTRAIT` | Accurate skin tones and gentle highlight roll-off. |
| **Nordic Landscape** | `LANDSCAPE` | Nuanced greens, clear blues and warm earth tones. |
| **Editorial** | `EDITORIAL` | Clean whites, refined contrast and polished colour. |
| **Fine Tonality** | `FINE` | Smooth tonal transitions with subtle micro-contrast. |

</details>

<details>
<summary><strong>Collection D — Analogue Film (9 profiles)</strong> · <em>Original stocks inspired by classic 35mm emulsions</em></summary>

| Profile | Dial Name | Character |
|---|---|---|
| **Portrait 400** | `PORTRAIT 400` | Pastel colour, creamy highlights, lifted shadows. |
| **Golden 200** | `GOLDEN` | Sunlit warm-yellow everyday colour with rich reds and yellows. |
| **Everyday 400** | `EVERYDAY` | Punchy consumer-negative contrast and visible grain. |
| **Vivid 100** | `VIVID 100` | Fine grain, saturated reds and blues, crisp contrast. |
| **Tungsten 800** | `TUNGSTEN` | Tungsten-balanced teal shadows with pronounced red halation. |
| **Verde 400** | `VERDE` | Fresh green-leaning colour with cyan shadows. |
| **Mono 400** | `MONO 400` | Classic forgiving black-and-white with broad midtones. |
| **Mono 3200** | `MONO 3200` | High-contrast, gritty high-speed monochrome with heavy grain. |
| **Disposable Flash** | `DISPOSABLE` | Direct-flash feel with green-cyan cast and strong vignette. |

</details>

<details>
<summary><strong>Custom Film Recipes (C1–C7) &amp; Local <code>.cube</code> LUT Import</strong></summary>

- Tune **22 parameters** per recipe: base profile, intensity, exposure, contrast, highlight/shadow tone, black level, highlight softness, saturation, temperature, tint, WB Shift A/B &amp; G/M, grain strength &amp; size, halation, bloom, sharpness, clarity, vignette, aspect ratio, and border/date stamp.
- Save, rename, duplicate, delete, and assign recipes to quick-access slots **C1–C7**.
- Import &amp; export recipes using a versioned local JSON schema (`still.recipe`, schema `1`).
- Import any standard 3D **`.cube`** LUT locally (automatically normalised to 33³ and processed offline).

</details>

---

## 🖼️ Signature Borders & Date Back

Borders are rendered at **full output resolution outside the photograph** (never cropping the image) and populate **only genuine hardware capture metadata** (never inventing camera brands or fake apertures).

<details>
<summary><strong>Explore all 6 Frame Styles &amp; 7 Aspect Ratios</strong></summary>

| Style | Description |
|---|---|
| **Nordic Signature** | Minimal white border, generous bottom margin, photographer signature/`STILL.`, date, focal length, fixed aperture, ISO, shutter speed. |
| **Analogue Date Back** | Glowing amber/orange quartz date stamp directly on the image (`'26 12 10`, `DEC 10 '26`, `10.12.2026`, optional time, configurable corner/opacity/glow). |
| **Editorial Frame** | Off-white ivory border (`#EAE6DC`) with serif title, optional caption, date, exposure and film recipe. |
| **Contact Sheet** | Matte-black film rebate with optional 35mm sprocket holes, frame counter (`▸ 01A`), recipe name and exposure readout. |
| **Instant Print** | Warm paper border with classic instant-photograph bottom margin and optional caption. |
| **Clean Capture** | Edge-to-edge photograph with no border or stamp. |

**Supported Aspect Ratios:** `4:3` (Native) · `3:2` (35mm) · `1:1` (Square) · `6:7` (Medium-format-inspired) · `4:5` (Portrait) · `16:9` (Cinematic) · `65:24` (Panoramic).

</details>

---

## 🎛️ Professional Controls

- **Three Shooting Modes:** `AUTO` · `FILM` · `MANUAL`
- **Camera Zoom:** Pinch the viewfinder or use the zoom slider; tap the magnification readout to reset to 1×, or use the 2× shortcut. Limits follow the active hardware lens.
- **Hardware-Verified Controls:** Manual ISO, Manual Shutter Speed, EV Compensation, Manual Focus + Tap-to-Focus + Long-Press AE/AF Lock, Manual White Balance (Kelvin + Tint), Multi-Lens Switching, Front/Rear Flip, Flash (`OFF`/`AUTO`/`ON`), Self-Timer (`3s`/`10s`).
- **Live Composition & Exposure Aids:** 64-bin Luminance Histogram, Highlight Zebra Warnings, Sobel Edge Focus Peaking, Composition Grids (Rule of Thirds, Golden Ratio, Crosshair), and Digital Spirit Level.
- **Honest Hardware Reporting:** Fixed apertures are shown read-only (e.g. `f/1.8 FIX`). Unsupported hardware controls or RAW streams are hidden/reported honestly — never faked.

---

## 🏗️ Architecture

```mermaid
flowchart TD
    UI["Flutter UI · Camera · Recipe Studio · Frame Studio · Film Roll"] --> CTRL["CameraController (Lifecycle · Controls · Isolate Queue)"]
    CTRL -- "MethodChannel / EventChannel" --> IOS["iOS Swift: AVFoundation · CoreImage/Metal · ImageIO · PhotoKit"]
    CTRL -- "MethodChannel / EventChannel" --> AND["Android Kotlin: Camera2 · OpenGL ES 3.0 · DngCreator · MediaStore"]
    CTRL -- "Isolate.run" --> ENG["Colour & Frame Engine: Linear Rec.709 · OKLCH · 33³ LUT · Grain/Halation · Full-Res Frames"]
    IOS -- "FlutterTexture (GPU)" --> UI
    AND -- "FlutterTexture (GPU)" --> UI
```

Further technical docs:
- [Architecture Overview](docs/ARCHITECTURE.md)
- [Native Camera Channel Contract](docs/NATIVE_CONTRACT.md)
- [Hardware Compatibility Matrix](docs/COMPATIBILITY_MATRIX.md)
- [Third-Party Licences](docs/THIRD_PARTY_LICENSES.md)

---

## 🛠️ Build from Source

<details>
<summary><strong>iOS (Personal iPhone via Xcode — Free Apple ID)</strong></summary>

```bash
git clone https://github.com/abhinavkumars1ngh/STILL.git
cd STILL
flutter pub get
cd ios && pod install && cd ..
open ios/Runner.xcworkspace
```

1. In Xcode, select **Runner → Signing & Capabilities**.
2. Choose your personal Apple ID under **Team** and set a unique **Bundle Identifier**.
3. Connect your iPhone and press **Run (⌘R)** — or run `flutter run --release`.

</details>

<details>
<summary><strong>Android (Release APK)</strong></summary>

```bash
git clone https://github.com/abhinavkumars1ngh/STILL.git
cd STILL
flutter pub get
flutter build apk --release
# Output: build/app/outputs/flutter-apk/app-release.apk
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

</details>

<details>
<summary><strong>Automated Tests &amp; Static Analysis</strong></summary>

```bash
flutter analyze lib/
flutter test
```

</details>

---

## 🔧 Troubleshooting

<details>
<summary><strong>Common Setup &amp; Device Questions</strong></summary>

| Issue | Solution |
|---|---|
| **Untrusted Developer on iPhone** | Go to **Settings → General → VPN & Device Management**, select your Apple ID, and tap **Trust**. |
| **RAW toggle on, but only JPEG/HEIF saved** | The active lens does not expose Bayer RAW; STILL. displays an honest fallback notice and saves max-resolution processed output. |
| **Device gets warm during extended shooting** | STILL. monitors native thermal state (`ProcessInfo` / `PowerManager`) and steps preview resolution down automatically to keep capture reliable. |
| **Imported `.cube` LUT rejected** | Only standard 3D `.cube` LUTs (`LUT_3D_SIZE` 2–129) are supported. |

</details>

---

<p align="center">
  <em>Built with Flutter, Swift, and Kotlin · 100% offline &amp; privacy-first.</em>
</p>
