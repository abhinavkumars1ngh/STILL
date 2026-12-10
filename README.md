<p align="center">
  <img src="assets/icon/still_icon_1024.png" width="128" height="128" alt="STILL. App Icon" />
</p>

<h1 align="center">STILL.</h1>
<p align="center"><em>A moment, as you remember it.</em></p>

STILL. is a free, offline, privacy-first digital film camera for **iOS 17+** and **Android 10+ (API 29+)** built with Flutter, native Swift (AVFoundation + Core Image / Metal + ImageIO + PhotoKit), and native Kotlin (Camera2 + OpenGL ES 3.0 + DngCreator + MediaStore).

- **100% offline & local processing** — zero cloud calls, zero accounts, zero ads, zero analytics, zero GPS permission.
- **27 original photographic profiles** across 4 curated collections (*Japanese Film*, *German Optics*, *Nordic Colour*, *Analogue Film*) baked into 33³ 3D LUTs shared between the live GPU preview and full-resolution still pipeline.
- **Custom Film Recipes** with C1–C7 quick slots, versioned JSON import/export, and local `.cube` 3D LUT import.
- **6 Signature Borders & Quartz Date Back styles** rendered at full output resolution outside the photograph (never cropping).
- **Integrated Film Roll gallery** with non-destructive recipe/border reprocessing, before/after comparison, favourites, RAW DNG retention, and optional 24/36-exposure virtual film roll mode.

---

## Build & Installation

### Prerequisites
- Flutter 3.38+ (`flutter doctor` clean for Android & Xcode)
- macOS with Xcode 16+ (for iOS builds)
- Android SDK API 29–36 + JDK 17 (for Android builds)

### 1. Install on your personal iPhone (Xcode, no paid backend required)
1. Connect your iPhone (e.g. iPhone SE 2020 running iOS 17+) via USB.
2. Fetch dependencies and install CocoaPods:
   ```bash
   cd /Users/abhinavkumarsingh/STILL
   flutter pub get
   cd ios && pod install && cd ..
   ```
3. Open the Xcode workspace:
   ```bash
   open ios/Runner.xcworkspace
   ```
4. In Xcode, select **Runner** → **Signing & Capabilities**, choose your personal Apple ID **Team**, and set a unique **Bundle Identifier** (e.g. `app.still.still.<yourname>`).
5. Select your connected iPhone and press **Run (⌘R)** — or from the terminal:
   ```bash
   flutter run --release
   ```
6. To verify a headless unsigned device build:
   ```bash
   flutter build ios --no-codesign --release
   ```

### 2. Install on Android (APK)
1. Build a release APK:
   ```bash
   cd /Users/abhinavkumarsingh/STILL
   flutter build apk --release
   ```
   The installable APK is written to:
   `build/app/outputs/flutter-apk/app-release.apk`
2. Install directly to a connected device (e.g. Samsung Galaxy S21):
   ```bash
   adb install -r build/app/outputs/flutter-apk/app-release.apk
   ```

### 3. Run Automated Tests
```bash
flutter analyze lib/
flutter test
```

---

## Documentation
- [Architecture](docs/ARCHITECTURE.md)
- [Native Camera Channel Contract](docs/NATIVE_CONTRACT.md)
- [Camera Hardware Compatibility Matrix](docs/COMPATIBILITY_MATRIX.md)
- [Third-Party Licences](docs/THIRD_PARTY_LICENSES.md)

---

## Troubleshooting

| Symptom | Cause & Resolution |
|---|---|
| **Camera screen shows permission prompt after denying** | Tap **Open System Settings** and enable Camera access. STILL. never requests location or full photo-library read access. |
| **RAW toggle is on, but only JPEG/HEIF is saved** | The active physical lens (e.g., front camera or certain ultra-wide sensors) does not expose Bayer RAW. STILL. displays an honest fallback notice and saves the highest-quality processed capture. |
| **HEIF option disabled in Settings** | The active device/platform does not advertise native HEIF encoding; STILL. falls back to maximum-quality JPEG. |
| **iOS Xcode signing error** | In `ios/Runner.xcworkspace` → Runner → Signing & Capabilities, select your Apple ID team and change the Bundle Identifier if `app.still.still` is already registered. |
| **Warm device / frame-rate drop on iPhone SE 2020** | STILL. listens to `ProcessInfo.thermalState` / `PowerManager.thermalStatus` and automatically steps preview quality down (`balanced` → `low`) and simplifies heavy low-frequency bloom/halation passes during `critical` thermal states. |
| **Imported `.cube` LUT rejected** | Ensure the file is a standard 3D `.cube` LUT (`LUT_3D_SIZE` between 2 and 129). 1D LUTs are rejected with an explicit message. |
