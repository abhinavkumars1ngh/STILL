# Third-Party Licences

STILL. intentionally keeps its dependency footprint minimal, offline-only, and free of analytics, cloud SDKs, or proprietary camera profiles.

## Direct Flutter Dependencies (`pubspec.yaml`)

| Package | Version Constraint | Licence | Purpose |
|---|---|---|---|
| `flutter` | SDK | BSD-3-Clause | Cross-platform UI framework |
| `cupertino_icons` | `^1.0.8` | MIT | Standard iOS iconography |
| `path_provider` | `^2.1.6` | BSD-3-Clause | Local application documents & cache directories |
| `share_plus` | `^13.3.1` | BSD-3-Clause | Native share sheet for photographs and exported recipe JSON |
| `file_picker` | `^13.6.0` | MIT | Local file selection for `.cube` LUTs and `.json` recipe imports |
| `image` | `^4.13.1` | MIT | Pure-Dart image utilities (fallback/test support) |

## Native Platform Dependencies

- **iOS:** Apple system frameworks only (`AVFoundation`, `CoreImage`, `CoreMotion`, `CoreMedia`, `ImageIO`, `Metal`, `Photos`, `AudioToolbox`, `UIKit`). No third-party CocoaPods beyond Flutter plugins.
- **Android:** AndroidX `androidx.exifinterface:exifinterface` (Apache-2.0) + Android SDK system APIs (`android.hardware.camera2`, `android.opengl`, `android.provider.MediaStore`, `android.media.MediaActionSound`).

## Colour Science & Assets

- OKLab colour space equations by Björn Ottosson (public domain / MIT).
- Fritsch–Carlson monotone cubic interpolation (standard numerical method).
- All 27 photographic profiles in `lib/core/film/profile_catalog.dart` are original mathematical parameter sets authored for STILL. Manufacturer and film stock names appear only in internal reference documentation (`inspiredBy`) and are not trademarks or proprietary profiles of STILL.

## Bundled preview photograph

`assets/samples/alpine_lake.jpg`: real alpine lake photograph from Unsplash.
Source: https://images.unsplash.com/photo-1470770841072-f978cf4d019e
License: https://unsplash.com/license (downloaded 11 December 2026).
The Unsplash license permits downloading, modifying, and distributing images,
including commercial use. Resized for offline camera/film/recipe/frame previews.
Previews demonstrate STILL's rendering, not photographs captured by the named camera models.

## Camera library photographs

See [Camera photograph credits](CAMERA_PHOTO_CREDITS.md) for model-specific sources, authors, and license notices. Credits are bundled offline and available by tapping a camera photo.

## Additional photographic reference scenes

- `assets/samples/portrait.png`: NASA portrait of astronaut Eileen Collins,
  public domain. Distributed through scikit-image's `astronaut` dataset.
- `assets/samples/night_launch.jpg`: SpaceX DSCOVR/Falcon 9 launch photograph,
  public domain. Distributed through scikit-image's `rocket` dataset.
- Provenance and rights: https://scikit-image.org/docs/0.20.x/api/skimage.data.html
- Original distributed files:
  https://github.com/scikit-image/scikit-image/tree/v0.19.3/skimage/data

These real photographs are reference scenes for original STILL renderings;
subjects and photographers do not endorse the application. Images are cropped
in the UI to fit preview tiles; the bundled source files are retained unchanged.
