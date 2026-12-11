import 'dart:convert';
import '../lenses/optical_settings.dart';

import '../frame/frame_settings.dart';
import 'aspect.dart';
import 'film_profile.dart';
import 'profile_catalog.dart';

/// A user-editable film recipe. Immutable; use [copyWith]. Serialised with a
/// versioned JSON schema ([schemaVersion]).
class FilmRecipe {
  static const int schemaVersion = 1;
  static const String fileFormat = 'still.recipe';

  final String id;
  final String name;
  final String baseProfileId;

  /// 0..1 — blend between the unprocessed camera image and the simulation.
  final double intensity;
  final double highlightTone; // -1..1 (+ darkens highlights)
  final double shadowTone; // -1..1 (+ brightens shadows)
  final double saturation; // -1..1
  final double contrast; // -1..1
  final double wbShiftAB; // -9..9 amber(+) – blue(-)
  final double wbShiftGM; // -9..9 magenta(+) – green(-)
  final double temperature; // -100..100 warm(+)
  final double tint; // -100..100 magenta(+)
  final double grain; // 0..100
  final double grainSize; // 0..100
  final double halation; // 0..100
  final double bloom; // 0..100
  final double sharpness; // 0..100
  final double clarity; // -100..100
  final double vignette; // 0..100
  final double exposure; // -2..2 EV (applied in the colour pipeline)
  final double blackLevel; // -100..100
  final double highlightSoftness; // 0..100
  final AspectOption aspect;
  final FrameSettings frame;
  final OpticalSettings optics;
  final String development;
  final Map<String, dynamic> captureContext;

  const FilmRecipe({
    required this.id,
    required this.name,
    required this.baseProfileId,
    this.intensity = 1.0,
    this.highlightTone = 0,
    this.shadowTone = 0,
    this.saturation = 0,
    this.contrast = 0,
    this.wbShiftAB = 0,
    this.wbShiftGM = 0,
    this.temperature = 0,
    this.tint = 0,
    this.grain = 10,
    this.grainSize = 30,
    this.halation = 0,
    this.bloom = 0,
    this.sharpness = 30,
    this.clarity = 0,
    this.vignette = 10,
    this.exposure = 0,
    this.blackLevel = 0,
    this.highlightSoftness = 0,
    this.aspect = AspectOption.r4x3,
    this.frame = const FrameSettings(),
    this.optics = const OpticalSettings(),
    this.development = 'normal',
    this.captureContext = const {},
  });

  /// New recipe seeded with a profile's spatial defaults.
  factory FilmRecipe.fromProfile(
    FilmProfile p, {
    required String id,
    String? name,
    AspectOption aspect = AspectOption.r4x3,
    FrameSettings? frame,
  }) => FilmRecipe(
    id: id,
    name: name ?? p.name,
    baseProfileId: p.id,
    grain: p.grain,
    grainSize: p.grainSize,
    halation: p.halation,
    bloom: p.bloom,
    sharpness: p.sharpness,
    clarity: p.clarity,
    vignette: p.vignette,
    aspect: aspect,
    frame: frame ?? const FrameSettings(),
  );

  FilmProfile get profile => ProfileCatalog.byId(baseProfileId);

  FilmRecipe copyWith({
    OpticalSettings? optics,
    String? development,
    Map<String, dynamic>? captureContext,
    String? id,
    String? name,
    String? baseProfileId,
    double? intensity,
    double? highlightTone,
    double? shadowTone,
    double? saturation,
    double? contrast,
    double? wbShiftAB,
    double? wbShiftGM,
    double? temperature,
    double? tint,
    double? grain,
    double? grainSize,
    double? halation,
    double? bloom,
    double? sharpness,
    double? clarity,
    double? vignette,
    double? exposure,
    double? blackLevel,
    double? highlightSoftness,
    AspectOption? aspect,
    FrameSettings? frame,
  }) => FilmRecipe(
    optics: optics ?? this.optics,
    development: development ?? this.development,
    captureContext: captureContext ?? this.captureContext,
    id: id ?? this.id,
    name: name ?? this.name,
    baseProfileId: baseProfileId ?? this.baseProfileId,
    intensity: intensity ?? this.intensity,
    highlightTone: highlightTone ?? this.highlightTone,
    shadowTone: shadowTone ?? this.shadowTone,
    saturation: saturation ?? this.saturation,
    contrast: contrast ?? this.contrast,
    wbShiftAB: wbShiftAB ?? this.wbShiftAB,
    wbShiftGM: wbShiftGM ?? this.wbShiftGM,
    temperature: temperature ?? this.temperature,
    tint: tint ?? this.tint,
    grain: grain ?? this.grain,
    grainSize: grainSize ?? this.grainSize,
    halation: halation ?? this.halation,
    bloom: bloom ?? this.bloom,
    sharpness: sharpness ?? this.sharpness,
    clarity: clarity ?? this.clarity,
    vignette: vignette ?? this.vignette,
    exposure: exposure ?? this.exposure,
    blackLevel: blackLevel ?? this.blackLevel,
    highlightSoftness: highlightSoftness ?? this.highlightSoftness,
    aspect: aspect ?? this.aspect,
    frame: frame ?? this.frame,
  );

  /// Key capturing every parameter that influences the baked LUT; used to
  /// cache LUTs and decide when to re-upload to the GPU.
  String get colorKey => [
    baseProfileId,
    development,
    intensity,
    highlightTone,
    shadowTone,
    saturation,
    contrast,
    wbShiftAB,
    wbShiftGM,
    temperature,
    tint,
    exposure,
    blackLevel,
    highlightSoftness,
  ].join('|');

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'baseProfile': baseProfileId,
    'intensity': intensity,
    'highlightTone': highlightTone,
    'shadowTone': shadowTone,
    'saturation': saturation,
    'contrast': contrast,
    'wbShiftAB': wbShiftAB,
    'wbShiftGM': wbShiftGM,
    'temperature': temperature,
    'tint': tint,
    'grain': grain,
    'grainSize': grainSize,
    'halation': halation,
    'bloom': bloom,
    'sharpness': sharpness,
    'clarity': clarity,
    'vignette': vignette,
    'exposure': exposure,
    'blackLevel': blackLevel,
    'highlightSoftness': highlightSoftness,
    'aspect': aspect.name,
    'frame': frame.toJson(),
    'optics': optics.toJson(),
    'development': development,
    'captureContext': captureContext,
  };

  factory FilmRecipe.fromJson(Map<String, dynamic> j) {
    double d(String k, double def) => (j[k] as num?)?.toDouble() ?? def;
    final base = (j['baseProfile'] as String?) ?? ProfileCatalog.all.first.id;
    final profile = ProfileCatalog.byId(base);
    return FilmRecipe(
      optics: OpticalSettings.fromJson(j['optics'] as Map<String, dynamic>?),
      captureContext: Map<String, dynamic>.from(
        j['captureContext'] as Map? ?? {},
      ),
      development: j['development'] as String? ?? 'normal',
      id:
          (j['id'] as String?) ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      name: (j['name'] as String?) ?? profile.name,
      baseProfileId: profile.id,
      intensity: d('intensity', 1).clamp(0.0, 1.0).toDouble(),
      highlightTone: d('highlightTone', 0).clamp(-1.0, 1.0).toDouble(),
      shadowTone: d('shadowTone', 0).clamp(-1.0, 1.0).toDouble(),
      saturation: d('saturation', 0).clamp(-1.0, 1.0).toDouble(),
      contrast: d('contrast', 0).clamp(-1.0, 1.0).toDouble(),
      wbShiftAB: d('wbShiftAB', 0).clamp(-9.0, 9.0).toDouble(),
      wbShiftGM: d('wbShiftGM', 0).clamp(-9.0, 9.0).toDouble(),
      temperature: d('temperature', 0).clamp(-100.0, 100.0).toDouble(),
      tint: d('tint', 0).clamp(-100.0, 100.0).toDouble(),
      grain: d('grain', profile.grain).clamp(0.0, 100.0).toDouble(),
      grainSize: d('grainSize', profile.grainSize).clamp(0.0, 100.0).toDouble(),
      halation: d('halation', profile.halation).clamp(0.0, 100.0).toDouble(),
      bloom: d('bloom', profile.bloom).clamp(0.0, 100.0).toDouble(),
      sharpness: d('sharpness', profile.sharpness).clamp(0.0, 100.0).toDouble(),
      clarity: d('clarity', profile.clarity).clamp(-100.0, 100.0).toDouble(),
      vignette: d('vignette', profile.vignette).clamp(0.0, 100.0).toDouble(),
      exposure: d('exposure', 0).clamp(-2.0, 2.0).toDouble(),
      blackLevel: d('blackLevel', 0).clamp(-100.0, 100.0).toDouble(),
      highlightSoftness: d('highlightSoftness', 0).clamp(0.0, 100.0).toDouble(),
      aspect: AspectOption.fromId(j['aspect'] as String?),
      frame: FrameSettings.fromJson(j['frame'] as Map<String, dynamic>?),
    );
  }

  // ------------------------------------------------------- import / export
  static String exportJson(List<FilmRecipe> recipes) =>
      const JsonEncoder.withIndent('  ').convert({
        'format': fileFormat,
        'schema': schemaVersion,
        'recipes': recipes.map((r) => r.toJson()).toList(),
      });

  /// Parses an export document (or a single bare recipe object). Throws
  /// [FormatException] for malformed or newer-schema input.
  static List<FilmRecipe> importJson(String text) {
    final dynamic root;
    try {
      root = jsonDecode(text);
    } catch (e) {
      throw const FormatException('Not valid JSON');
    }
    if (root is! Map<String, dynamic>) {
      throw const FormatException('Unexpected document structure');
    }
    if (root['format'] == null && root['baseProfile'] != null) {
      return [FilmRecipe.fromJson(root)];
    }
    if (root['format'] != fileFormat) {
      throw const FormatException('Not a STILL. recipe file');
    }
    final schema = (root['schema'] as num?)?.toInt() ?? 0;
    if (schema > schemaVersion) {
      throw FormatException(
        'Recipe schema $schema is newer than supported ($schemaVersion)',
      );
    }
    final list = root['recipes'];
    if (list is! List) throw const FormatException('Missing recipes list');
    return list
        .whereType<Map<String, dynamic>>()
        .map(FilmRecipe.fromJson)
        .toList();
  }
}
