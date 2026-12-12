import '../film/aspect.dart';
import '../film/film_profile.dart';
import '../film/film_stock.dart';
import '../film/profile_catalog.dart';
import 'camera_manufacturer.dart';

enum CameraCategory { digital, analogue }

enum CameraSilhouetteKind {
  compactRangefinder, // X100VI, Q3, Contax T2, Ricoh GR
  slrMirrorless, // X-T5, SL3, Nikon F3, Canon AE-1, Pentax K1000
  classicRangefinder, // M11, M6, M3, Leica IIIf, Canonet QL17
  mediumFormatModern, // GFX 100 II, X2D 100C, H6D-100c, Mamiya 645 AFD
  modularBack, // 907X & CFV 100C
  mediumFormatCube, // Hasselblad 500C/M, 205FCC, Mamiya RZ67, RB67
  panoramic, // XPan, XPan II, TX-1, Horizon Perfekt
  tlr, // Rolleiflex 2.8F, Mamiya C330, Yashica Mat-124G
  pointAndShoot, // Olympus Mju-II, Yashica T4, Contax T3, Leica Minilux
  instantFolding, // Polaroid SX-70, SLR 680
  instantBox, // Polaroid 600, Instax Mini 90, Instax Wide 300, Holga 120N
  largeFormatView, // Graflex Speed Graphic, Linhof Technika, Sinar P2
  halfFrame, // Pentax 17, Olympus PEN FT
}

/// Optional camera-specific viewfinder/shooting experience archetype.
enum ShootingExperience {
  standard,
  mediumFormat,
  rangefinder,
  pointAndShoot,
  halfFrame,
  panoramic,
  instant,
  largeFormat,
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

  factory CameraBaseRendering.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const CameraBaseRendering();
    double d(String k, [double def = 0]) => (m[k] as num?)?.toDouble() ?? def;
    return CameraBaseRendering(
      contrastDelta: d('contrast'),
      saturationDelta: d('saturation'),
      highlightToneDelta: d('highlightTone'),
      shadowToneDelta: d('shadowTone'),
      temperatureDelta: d('temperature'),
      tintDelta: d('tint'),
      grainScale: d('grainScale', 1.0),
      clarityDelta: d('clarity'),
      sharpnessDelta: d('sharpness'),
      highlightSoftnessDelta: d('highlightSoftness'),
    );
  }
}

/// Structured, data-driven definition of an iconic camera model in STILL.
///
/// Kept strictly separate from actual smartphone hardware capabilities
/// (`CameraLensInfo`). Selecting a camera profile never alters hardware
/// detection or pretends the phone has another sensor or aperture.
class CameraProfile {
  final String id;
  final CameraManufacturer manufacturer;
  final String modelName; // e.g. "Hasselblad 205FCC"
  final String shortModelName; // e.g. "205FCC"
  final int introYear; // verified introduction year
  final String cameraType; // e.g. "Medium-Format SLR"
  final CameraCategory category;
  final String filmFormatLabel; // e.g. "120 Medium Format (6×6)"
  final List<String> filmFormats; // e.g. ['120'], ['135'], ['sheet4x5'], ['instant'], ['digital']
  final String mountSystem; // e.g. "Hasselblad V (F / FE / C / CF)"
  final bool fixedLens;
  final List<String> recommendedLenses; // reference lens names (never written to EXIF)
  final List<String> collections; // curated heritage collections
  final ShootingExperience experience;
  final CameraBaseRendering baseRendering;
  final List<String> compatibleFilmIds;
  final String defaultFilmId;
  final String recommendedFramePresetId;
  final AspectOption recommendedAspect;
  final List<AspectOption> supportedAspects;
  final bool monochromeOnly;
  final String description;
  final String bestFor;
  final String historicalNotes;
  final String sourceReference;
  final String disclaimerNote;
  final CameraSilhouetteKind silhouette;
  final bool supportsPhoto;
  final bool supportsVideo;
  final bool supportsProPhoto;
  final bool supportsProVideo;
  final String videoCapabilityNote;

  const CameraProfile({
    required this.id,
    required this.manufacturer,
    required this.modelName,
    required this.shortModelName,
    this.introYear = 2020,
    this.cameraType = 'Camera',
    required this.category,
    required this.filmFormatLabel,
    this.filmFormats = const ['digital'],
    this.mountSystem = '',
    this.fixedLens = false,
    this.recommendedLenses = const [],
    this.collections = const [],
    this.experience = ShootingExperience.standard,
    this.baseRendering = const CameraBaseRendering(),
    required this.compatibleFilmIds,
    required this.defaultFilmId,
    required this.recommendedFramePresetId,
    this.recommendedAspect = AspectOption.r4x3,
    this.supportedAspects = const [],
    this.monochromeOnly = false,
    required this.description,
    required this.bestFor,
    this.historicalNotes = '',
    this.sourceReference = '',
    required this.disclaimerNote,
    required this.silhouette,
    this.supportsPhoto = true,
    this.supportsVideo = false,
    this.supportsProPhoto = true,
    this.supportsProVideo = false,
    this.videoCapabilityNote = '',
  });

  /// Decade/era label derived from [introYear] for library filtering.
  String get eraLabel {
    if (introYear >= 2020) return '2020s';
    if (introYear >= 2010) return '2010s';
    if (introYear >= 2000) return '2000s';
    if (introYear >= 1990) return '1990s';
    if (introYear >= 1980) return '1980s';
    if (introYear >= 1970) return '1970s';
    if (introYear >= 1960) return '1960s';
    if (introYear >= 1950) return '1950s';
    return 'Pre-1950';
  }

  /// Explicit style label printed on frames so the photograph never falsely
  /// claims to have been shot on the physical manufacturer camera.
  String get frameStyleLabel => '${modelName.toUpperCase()} STYLE';

  List<FilmProfile> get compatibleFilms {
    final seen = <String>{};
    final result = <FilmProfile>[];
    for (final fid in compatibleFilmIds) {
      if (ProfileCatalog.exists(fid) && seen.add(fid)) {
        result.add(ProfileCatalog.byId(fid));
      } else if (FilmStockCatalog.byId.containsKey(fid) && seen.add(fid)) {
        result.add(FilmStockCatalog.byId[fid]!.toProfile());
      }
    }
    for (final f in FilmStockCatalog.profiles) {
      if (isFilmCompatible(f.id) && seen.add(f.id)) {
        result.add(f);
      }
    }
    return result;
  }

  FilmProfile get defaultFilm {
    if (ProfileCatalog.exists(defaultFilmId)) {
      return ProfileCatalog.byId(defaultFilmId);
    }
    final stock = FilmStockCatalog.byId[defaultFilmId];
    if (stock != null) return stock.toProfile();
    return ProfileCatalog.all.first;
  }

  bool isFilmCompatible(String filmId) {
    final stock = FilmStockCatalog.byId[filmId];
    if (stock == null) return compatibleFilmIds.contains(filmId);
    if (monochromeOnly && !stock.mono) return false;
    if (category == CameraCategory.digital) {
      return true; // digital cameras can also use extended film stocks
    }
    if (filmFormats.contains('instant')) {
      return stock.category.toLowerCase().contains('instant') ||
          stock.formats.contains('instant') ||
          compatibleFilmIds.contains(filmId);
    }
    if (filmFormats.contains('sheet4x5')) {
      return stock.formats.contains('4x5') ||
          stock.formats.contains('120') ||
          compatibleFilmIds.contains(filmId);
    }
    if (filmFormats.contains('120') && filmFormats.contains('135')) {
      return stock.formats.contains('120') || stock.formats.contains('135');
    }
    if (filmFormats.contains('120')) {
      return stock.formats.contains('120');
    }
    return stock.formats.contains('135');
  }
}
