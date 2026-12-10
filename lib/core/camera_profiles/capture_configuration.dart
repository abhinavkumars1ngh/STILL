import '../film/aspect.dart';
import '../film/film_profile.dart';
import '../film/profile_catalog.dart';
import '../film/recipe.dart';
import '../frame/frame_settings.dart';
import 'camera_profile.dart';

/// Combines a [CameraProfile] base character + a compatible [FilmProfile] +
/// [FrameSettings] + [AspectOption] into a single coherent [FilmRecipe] without
/// double-stacking conflicting contrast/saturation passes.
class CaptureConfiguration {
  final CameraProfile camera;
  final FilmProfile film;
  final FrameSettings frame;
  final AspectOption aspect;

  const CaptureConfiguration({
    required this.camera,
    required this.film,
    required this.frame,
    required this.aspect,
  });

  /// Builds the unified [FilmRecipe] fed into `ColorPipeline` and `PixelPipeline`.
  FilmRecipe toRecipe() {
    // Enforce camera compatibility (e.g. Leica M11 Monochrom never receives a
    // colour film even if callers pass an incompatible id).
    final safeFilm = camera.isFilmCompatible(film.id)
        ? film
        : ProfileCatalog.byId(camera.defaultFilmId);
    final b = camera.baseRendering;

    return FilmRecipe(
      id: 'cam_${camera.id}__${safeFilm.id}',
      name: '${camera.shortModelName} · ${safeFilm.name}',
      baseProfileId: safeFilm.id,
      intensity: 1.0,
      contrast: b.contrastDelta.clamp(-1.0, 1.0),
      saturation: safeFilm.mono ? 0.0 : b.saturationDelta.clamp(-1.0, 1.0),
      highlightTone: b.highlightToneDelta.clamp(-1.0, 1.0),
      shadowTone: b.shadowToneDelta.clamp(-1.0, 1.0),
      temperature: b.temperatureDelta.clamp(-100.0, 100.0),
      tint: b.tintDelta.clamp(-100.0, 100.0),
      grain: (safeFilm.grain * b.grainScale).clamp(0.0, 100.0),
      grainSize: safeFilm.grainSize,
      halation: safeFilm.halation,
      bloom: safeFilm.bloom,
      sharpness: (safeFilm.sharpness + b.sharpnessDelta).clamp(0.0, 100.0),
      clarity: (safeFilm.clarity + b.clarityDelta).clamp(-100.0, 100.0),
      vignette: safeFilm.vignette,
      highlightSoftness: b.highlightSoftnessDelta.clamp(0.0, 100.0),
      aspect: aspect,
      frame: frame.copyWith(styleLabel: camera.frameStyleLabel),
    );
  }
}
