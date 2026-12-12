import '../catalog/camera_data.dart';
import '../film/aspect.dart';
import 'camera_manufacturer.dart';
import 'camera_profile.dart';

/// Data-driven Photographic Heritage camera catalogue (191 individually
/// researched camera bodies across 16 manufacturers and 13 curated collections).
///
/// Backed by the generated `cameraCatalogData` asset so new camera bodies,
/// formats, lens systems, and collections can be added without modifying UI code.
class CameraCatalog {
  const CameraCatalog._();

  static const String disclaimerText =
      'Software rendering inspired by the historical photographic aesthetic '
      'and format of the referenced camera. Not an official manufacturer '
      'profile; actual smartphone camera hardware, sensor, and aperture are '
      'always preserved in EXIF metadata.';

  /// All curated Photographic Heritage collections in display order.
  static const List<String> collections = [
    'The Icons',
    'Medium Format Legends',
    'Street Photography',
    'Fashion & Editorial',
    'Classic Rangefinders',
    'Vintage Point-and-Shoot',
    'Professional SLRs',
    'Japanese Film Cameras',
    'Cinematic & Panoramic',
    'Instant Photography',
    'Experimental Photography',
    'Large Format',
    'Modern Digital',
  ];

  static final List<CameraProfile> all = List<CameraProfile>.unmodifiable(
    _loadAll(),
  );

  static final Map<String, CameraProfile> _byIdMap = {
    for (final c in all) c.id: c,
  };

  static CameraProfile get defaultCamera => byId('fuji_x100vi');

  static CameraProfile byId(String id) => _byIdMap[id] ?? defaultCamera;

  static bool containsId(String id) => _byIdMap.containsKey(id);

  static List<CameraProfile> forManufacturer(CameraManufacturer m) =>
      all.where((c) => c.manufacturer == m).toList(growable: false);

  static List<CameraProfile> inCollection(String collectionName) => all
      .where((c) => c.collections.contains(collectionName))
      .toList(growable: false);

  static List<String> get availableEras {
    final seen = <String>{};
    final eras = <String>[];
    for (final c in all) {
      if (seen.add(c.eraLabel)) eras.add(c.eraLabel);
    }
    return eras;
  }

  static List<CameraProfile> search({
    String query = '',
    CameraManufacturer? manufacturer,
    String? collection,
    CameraCategory? category,
    String? eraLabel,
    String? filmFormat,
    bool? supportsVideo,
    bool favouritesOnly = false,
    Set<String> favouriteIds = const {},
  }) {
    final q = query.trim().toLowerCase();
    return all.where((c) {
      if (manufacturer != null && c.manufacturer != manufacturer) return false;
      if (collection != null && !c.collections.contains(collection)) {
        return false;
      }
      if (category != null && c.category != category) return false;
      if (eraLabel != null && c.eraLabel != eraLabel) return false;
      if (filmFormat != null && !c.filmFormats.contains(filmFormat)) {
        return false;
      }
      if (supportsVideo != null && c.supportsVideo != supportsVideo) {
        return false;
      }
      if (favouritesOnly && !favouriteIds.contains(c.id)) return false;
      if (q.isNotEmpty) {
        final haystack = [
          c.modelName,
          c.shortModelName,
          c.manufacturer.displayName,
          c.cameraType,
          c.filmFormatLabel,
          c.mountSystem,
          c.description,
          c.bestFor,
          c.introYear.toString(),
          ...c.recommendedLenses,
          ...c.collections,
        ].join(' ').toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList(growable: false);
  }

  static List<CameraProfile> _loadAll() {
    final rawList = (cameraCatalogData['cameras'] as List<dynamic>? ?? const []);
    return rawList.map((raw) {
      final m = raw as Map<String, dynamic>;
      final mfg = _parseManufacturer(m['manufacturer'] as String);
      final cat = (m['category'] as String) == 'analogue'
          ? CameraCategory.analogue
          : CameraCategory.digital;
      final defaultAspect = _parseAspect(m['recommendedAspect'] as String);
      final supportedAspectsRaw =
          (m['supportedAspects'] as List<dynamic>? ?? const []);
      final supportedAspects = supportedAspectsRaw.isEmpty
          ? <AspectOption>[defaultAspect]
          : supportedAspectsRaw
              .map((a) => _parseAspect(a as String))
              .toList(growable: false);

      return CameraProfile(
        id: m['id'] as String,
        manufacturer: mfg,
        modelName: m['modelName'] as String,
        shortModelName: m['shortModelName'] as String,
        category: cat,
        filmFormatLabel: m['filmFormatLabel'] as String,
        baseRendering: CameraBaseRendering.fromMap(
          m['baseRendering'] as Map<String, dynamic>?,
        ),
        compatibleFilmIds: List<String>.unmodifiable(
          (m['compatibleFilmIds'] as List<dynamic>).cast<String>(),
        ),
        defaultFilmId: m['defaultFilmId'] as String,
        recommendedFramePresetId: m['recommendedFramePresetId'] as String,
        recommendedAspect: defaultAspect,
        description: m['description'] as String,
        bestFor: m['bestFor'] as String,
        disclaimerNote: disclaimerText,
        silhouette: _parseSilhouette(m['silhouette'] as String),
        monochromeOnly: (m['monochromeOnly'] as bool?) ?? false,
        introYear: (m['introYear'] as num?)?.toInt() ?? 2000,
        cameraType: (m['cameraType'] as String?) ?? 'Camera',
        filmFormats: List<String>.unmodifiable(
          (m['filmFormats'] as List<dynamic>? ?? const ['digital'])
              .cast<String>(),
        ),
        mountSystem: (m['mountSystem'] as String?) ?? 'Fixed Lens',
        fixedLens: (m['fixedLens'] as bool?) ?? false,
        recommendedLenses: List<String>.unmodifiable(
          (m['recommendedLenses'] as List<dynamic>? ?? const []).cast<String>(),
        ),
        collections: List<String>.unmodifiable(
          (m['collections'] as List<dynamic>? ?? const []).cast<String>(),
        ),
        experience: _parseExperience(m['experience'] as String?),
        supportedAspects: List<AspectOption>.unmodifiable(supportedAspects),
        historicalNotes: (m['historicalNotes'] as String?) ?? '',
        sourceReference: (m['sourceReference'] as String?) ?? '',
        supportsPhoto: (m['supportsPhoto'] as bool?) ?? true,
        supportsVideo: (m['supportsVideo'] as bool?) ?? false,
        supportsProPhoto: (m['supportsProPhoto'] as bool?) ?? true,
        supportsProVideo: (m['supportsProVideo'] as bool?) ?? false,
        videoCapabilityNote: (m['videoCapabilityNote'] as String?) ?? '',
      );
    }).toList(growable: false);
  }

  static CameraManufacturer _parseManufacturer(String name) =>
      CameraManufacturer.values.firstWhere(
        (m) => m.name == name,
        orElse: () => CameraManufacturer.fujifilm,
      );

  static AspectOption _parseAspect(String name) =>
      AspectOption.values.firstWhere(
        (a) => a.name == name,
        orElse: () => AspectOption.r3x2,
      );

  static CameraSilhouetteKind _parseSilhouette(String name) =>
      CameraSilhouetteKind.values.firstWhere(
        (s) => s.name == name,
        orElse: () => CameraSilhouetteKind.classicRangefinder,
      );

  static ShootingExperience _parseExperience(String? name) =>
      ShootingExperience.values.firstWhere(
        (e) => e.name == name,
        orElse: () => ShootingExperience.standard,
      );
}
