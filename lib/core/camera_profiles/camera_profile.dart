import '../film/aspect.dart';
import '../film/film_profile.dart';
import '../film/film_stock.dart';
import '../film/profile_catalog.dart';
import 'camera_manufacturer.dart';

enum CameraCategory { digital, analogue }

enum CameraSilhouetteKind {
  compactRangefinder, // X100VI, X100V, Q3, Q2
  slrMirrorless, // X-T5, X-S20, SL3
  classicRangefinder, // X-Pro3, M11, M10, M11 Monochrom, M6, M3
  mediumFormatModern, // GFX 100 II, GFX 100S II, X2D 100C, X1D II 50C
  modularBack, // 907X & CFV 100C
  mediumFormatCube, // 500C/M, 503CW
  panoramic, // XPan
}

/// Subtle, defensible per-camera base rendering adjustments applied on top of
/// the active film profile so each camera body has coherent character without
/// double-stacking aggressive contrast or saturation.
class CameraBaseRendering {
  final double contrastDelta; // -0.2..0.2
  final double saturationDelta; // -0.2..0.2
  final double highlightToneDelta; // -0.25..0.25
  final double shadowToneDelta; // -0.25..0.25
  final double temperatureDelta; // -20..20
  final double tintDelta; // -20..20
  final double grainScale; // multiplier (0.5..1.4)
  final double clarityDelta; // -20..20
  final double sharpnessDelta; // -20..20
  final double highlightSoftnessDelta; // 0..30

  const CameraBaseRendering({
    this.contrastDelta = 0,
    this.saturationDelta = 0,
    this.highlightToneDelta = 0,
    this.shadowToneDelta = 0,
    this.temperatureDelta = 0,
    this.tintDelta = 0,
    this.grainScale = 1.0,
    this.clarityDelta = 0,
    this.sharpnessDelta = 0,
    this.highlightSoftnessDelta = 0,
  });
}

/// Structured, data-driven definition of a camera model in STILL.
///
/// Kept strictly separate from actual smartphone hardware capabilities
/// (`CameraLensInfo`). Selecting a camera profile never alters hardware
/// detection or pretends the phone has another sensor or aperture.
class CameraProfile {
  final String id;
  final CameraManufacturer manufacturer;
  final String modelName; // e.g. "Fujifilm X100VI"
  final String shortModelName; // e.g. "X100VI"
  final CameraCategory category;
  final String
  filmFormatLabel; // e.g. "Digital", "35mm Film", "120 Medium Format"
  final CameraBaseRendering baseRendering;
  final List<String> compatibleFilmIds;
  final String defaultFilmId;
  final String recommendedFramePresetId;
  final AspectOption recommendedAspect;
  final bool monochromeOnly;
  final String description;
  final String bestFor;
  final String disclaimerNote;
  final CameraSilhouetteKind silhouette;

  const CameraProfile({
    required this.id,
    required this.manufacturer,
    required this.modelName,
    required this.shortModelName,
    required this.category,
    required this.filmFormatLabel,
    this.baseRendering = const CameraBaseRendering(),
    required this.compatibleFilmIds,
    required this.defaultFilmId,
    required this.recommendedFramePresetId,
    this.recommendedAspect = AspectOption.r4x3,
    this.monochromeOnly = false,
    required this.description,
    required this.bestFor,
    required this.disclaimerNote,
    required this.silhouette,
  });

  /// Explicit style label printed on frames so the photograph never falsely
  /// claims to have been shot on the physical manufacturer camera.
  String get frameStyleLabel => '${modelName.toUpperCase()} STYLE';

  List<FilmProfile> get compatibleFilms => [
    ...compatibleFilmIds.where(ProfileCatalog.exists).map(ProfileCatalog.byId),
    ...FilmStockCatalog.profiles.where((f) => isFilmCompatible(f.id)),
  ];

  FilmProfile get defaultFilm => ProfileCatalog.byId(defaultFilmId);

  bool isFilmCompatible(String filmId) {
    final stock = FilmStockCatalog.byId[filmId];
    if (stock == null) return compatibleFilmIds.contains(filmId);
    if (monochromeOnly && !stock.mono) return false;
    if (category == CameraCategory.digital) {
      return true; // explicitly extended simulations in UI
    }
    return stock.formats.contains(
      filmFormatLabel.contains('120') ? '120' : '135',
    );
  }
}
