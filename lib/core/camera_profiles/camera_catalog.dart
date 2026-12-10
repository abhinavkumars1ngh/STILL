import '../film/aspect.dart';
import 'camera_manufacturer.dart';
import 'camera_profile.dart';
import 'frame_preset.dart';

/// Data-driven catalogue of all 21 camera profiles across Fujifilm, Leica, and
/// Hasselblad.
///
/// Compatibility notes:
/// - Digital Fujifilm film lists reflect model-era availability (e.g., Reala Ace
///   on X100VI / GFX 100 II / GFX 100S II; Nostalgic Neg on X-Processor 5 &
///   GFX bodies; Classic Neg across all listed modern X/GFX bodies).
/// - Leica M11 Monochrom is monochrome-only and hides incompatible colour looks.
/// - Analogue 35mm cameras (Leica M6, M3, Hasselblad XPan) expose 35mm stocks.
/// - Medium-format 120 cameras (Hasselblad 500C/M, 503CW) expose 120-compatible
///   stocks (excluding 35mm-only stocks like Superia 400).
class CameraCatalog {
  const CameraCatalog._();

  // Digital Fujifilm simulation groups (by camera generation)
  static const List<String> _fujiGen5 = [
    'jp_documentary_chrome', // Classic Chrome
    'jp_nostalgia_negative', // Classic Negative
    'jp_amber_nostalgia', // Nostalgic Negative
    'jp_reala_ace', // Reala Ace
    'jp_everyday_balanced', // Provia
    'jp_vivid_landscape', // Velvia
    'jp_soft_portrait', // Astia
    'jp_cinema_soft', // Eterna
    'jp_eterna_bleach', // Eterna Bleach Bypass
    'jp_expressive_mono', // Acros
    'jp_monochrome', // Monochrome
    'jp_sepia', // Sepia
  ];

  static const List<String> _fujiGen5NoReala = [
    'jp_documentary_chrome',
    'jp_nostalgia_negative',
    'jp_amber_nostalgia',
    'jp_everyday_balanced',
    'jp_vivid_landscape',
    'jp_soft_portrait',
    'jp_cinema_soft',
    'jp_eterna_bleach',
    'jp_expressive_mono',
    'jp_monochrome',
    'jp_sepia',
  ];

  static const List<String> _fujiGen4 = [
    'jp_documentary_chrome',
    'jp_nostalgia_negative',
    'jp_everyday_balanced',
    'jp_vivid_landscape',
    'jp_soft_portrait',
    'jp_cinema_soft',
    'jp_eterna_bleach',
    'jp_expressive_mono',
    'jp_monochrome',
    'jp_sepia',
  ];

  // Digital Leica colour & monochrome looks
  static const List<String> _leicaDigitalFull = [
    'de_standard_rich', // Leica Standard
    'de_vivid_contrast', // Leica Vivid
    'de_natural', // Leica Natural
    'de_street_depth', // Leica Contemporary
    'de_soft_warm', // Leica Classic
    'de_monochrome_detail', // Leica Monochrome
  ];

  static const List<String> _leicaDigitalCore = [
    'de_standard_rich',
    'de_vivid_contrast',
    'de_natural',
    'de_monochrome_detail',
  ];

  static const List<String> _leicaMonoOnly = [
    'de_monochrome_detail', // Leica Monochrome
    'jp_expressive_mono', // High-detail B&W
    'an_trix_400', // Classic gritty B&W
    'an_mono_400', // Broad-midtone B&W
  ];

  // Digital Hasselblad STILL. inspired profiles
  static const List<String> _hasselbladDigital = [
    'nd_natural', // Natural Colour
    'nd_portrait', // Portrait
    'nd_landscape', // Landscape
    'nd_editorial', // Editorial
    'nd_fine_tonality', // Soft Colour
    'nd_bw', // Black & White
  ];

  // Analogue 35mm film stocks (Leica M6, M3, Hasselblad XPan)
  static const List<String> _film35mmStocks = [
    'an_portrait_400', // Kodak Portra 400
    'an_portrait_160', // Kodak Portra 160
    'an_portrait_800', // Kodak Portra 800
    'an_golden_200', // Kodak Gold 200
    'an_vivid_100', // Kodak Ektar 100
    'an_trix_400', // Kodak Tri-X 400
    'an_pro_400h', // Fujicolor Pro 400H
    'an_verde_400', // Fujicolor Superia 400 (35mm)
    'an_tungsten_800', // CineStill 800T
    'an_mono_400', // Ilford HP5 Plus
    'an_mono_3200', // Ilford Delta 3200
  ];

  // Medium-format 120 film stocks (Hasselblad 500C/M, 503CW — no 35mm-only Superia 400)
  static const List<String> _film120Stocks = [
    'an_portrait_400',
    'an_portrait_160',
    'an_portrait_800',
    'an_golden_200',
    'an_vivid_100',
    'an_trix_400',
    'an_pro_400h',
    'an_tungsten_800',
    'an_mono_400',
    'an_mono_3200',
  ];

  static const String _disclaimer =
      'Software rendering inspired by this camera’s photographic aesthetic. '
      'Not an official manufacturer profile; EXIF always records your actual phone.';

  static final List<CameraProfile> all = List.unmodifiable([
    // =============================================================== FUJIFILM (7)
    const CameraProfile(
      id: 'fuji_x100vi',
      manufacturer: CameraManufacturer.fujifilm,
      modelName: 'Fujifilm X100VI',
      shortModelName: 'X100VI',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Compact',
      baseRendering: CameraBaseRendering(
        contrastDelta: 0.03,
        highlightSoftnessDelta: 8,
        grainScale: 0.95,
      ),
      compatibleFilmIds: _fujiGen5,
      defaultFilmId: 'jp_documentary_chrome',
      recommendedFramePresetId: FramePreset.fujifilmClassic,
      recommendedAspect: AspectOption.r3x2,
      description: 'Nostalgic colours and timeless everyday photography.',
      bestFor: 'Street photography, travel, cafés and daily memories.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.compactRangefinder,
    ),
    const CameraProfile(
      id: 'fuji_x100v',
      manufacturer: CameraManufacturer.fujifilm,
      modelName: 'Fujifilm X100V',
      shortModelName: 'X100V',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Compact',
      baseRendering: CameraBaseRendering(
        temperatureDelta: 4,
        highlightSoftnessDelta: 12,
        grainScale: 1.05,
      ),
      compatibleFilmIds: _fujiGen4,
      defaultFilmId: 'jp_nostalgia_negative',
      recommendedFramePresetId: FramePreset.fujifilmDate,
      recommendedAspect: AspectOption.r3x2,
      description: 'Warm, filmic everyday rendering with soft highlight roll-off.',
      bestFor: 'Candid travel, golden-hour walks and casual snapshots.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.compactRangefinder,
    ),
    const CameraProfile(
      id: 'fuji_xt5',
      manufacturer: CameraManufacturer.fujifilm,
      modelName: 'Fujifilm X-T5',
      shortModelName: 'X-T5',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Mirrorless',
      baseRendering: CameraBaseRendering(
        sharpnessDelta: 8,
        clarityDelta: 6,
        grainScale: 0.85,
      ),
      compatibleFilmIds: _fujiGen5NoReala,
      defaultFilmId: 'jp_everyday_balanced',
      recommendedFramePresetId: FramePreset.fujifilmClassic,
      recommendedAspect: AspectOption.r3x2,
      description: 'Crisp, balanced colour built for classic still photography.',
      bestFor: 'Landscapes, documentary reportage and all-around shooting.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.slrMirrorless,
    ),
    const CameraProfile(
      id: 'fuji_xpro3',
      manufacturer: CameraManufacturer.fujifilm,
      modelName: 'Fujifilm X-Pro3',
      shortModelName: 'X-Pro3',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Rangefinder',
      baseRendering: CameraBaseRendering(
        contrastDelta: 0.06,
        shadowToneDelta: -0.05,
        grainScale: 1.15,
      ),
      compatibleFilmIds: _fujiGen4,
      defaultFilmId: 'jp_nostalgia_negative',
      recommendedFramePresetId: FramePreset.fujifilmDate,
      recommendedAspect: AspectOption.r3x2,
      description: 'Deliberate, film-first shooting with punchy contrast and grain.',
      bestFor: 'Unfiltered street photography and personal photo essays.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.classicRangefinder,
    ),
    const CameraProfile(
      id: 'fuji_xs20',
      manufacturer: CameraManufacturer.fujifilm,
      modelName: 'Fujifilm X-S20',
      shortModelName: 'X-S20',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Hybrid',
      baseRendering: CameraBaseRendering(
        saturationDelta: 0.04,
        grainScale: 0.8,
      ),
      compatibleFilmIds: _fujiGen5NoReala,
      defaultFilmId: 'jp_amber_nostalgia',
      recommendedFramePresetId: FramePreset.fujifilmClassic,
      recommendedAspect: AspectOption.r3x2,
      description: 'Clean, approachable colour with lively modern warmth.',
      bestFor: 'Everyday portraits, travel diaries and family moments.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.slrMirrorless,
    ),
    const CameraProfile(
      id: 'fuji_gfx100ii',
      manufacturer: CameraManufacturer.fujifilm,
      modelName: 'Fujifilm GFX 100 II',
      shortModelName: 'GFX 100 II',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Medium-Format Style',
      baseRendering: CameraBaseRendering(
        highlightSoftnessDelta: 14,
        clarityDelta: 8,
        grainScale: 0.65,
      ),
      compatibleFilmIds: _fujiGen5,
      defaultFilmId: 'jp_reala_ace',
      recommendedFramePresetId: FramePreset.fujifilmClassic,
      recommendedAspect: AspectOption.r4x3,
      description: 'Refined tonal gradation, fine detail and effortless depth.',
      bestFor: 'Editorial portraits, architecture and fine-art landscapes.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.mediumFormatModern,
    ),
    const CameraProfile(
      id: 'fuji_gfx100sii',
      manufacturer: CameraManufacturer.fujifilm,
      modelName: 'Fujifilm GFX 100S II',
      shortModelName: 'GFX 100S II',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Medium-Format Style',
      baseRendering: CameraBaseRendering(
        highlightSoftnessDelta: 12,
        saturationDelta: -0.02,
        grainScale: 0.7,
      ),
      compatibleFilmIds: _fujiGen5,
      defaultFilmId: 'jp_amber_nostalgia',
      recommendedFramePresetId: FramePreset.fujifilmClassic,
      recommendedAspect: AspectOption.r4x3,
      description: 'Smooth highlight roll-off and rich, understated colour.',
      bestFor: 'Travel portraiture, quiet landscapes and studio studies.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.mediumFormatModern,
    ),

    // ================================================================= LEICA (8)
    const CameraProfile(
      id: 'leica_m11',
      manufacturer: CameraManufacturer.leica,
      modelName: 'Leica M11',
      shortModelName: 'M11',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Rangefinder',
      baseRendering: CameraBaseRendering(
        contrastDelta: 0.06,
        clarityDelta: 8,
        grainScale: 0.8,
      ),
      compatibleFilmIds: _leicaDigitalFull,
      defaultFilmId: 'de_standard_rich',
      recommendedFramePresetId: FramePreset.leicaMinimal,
      recommendedAspect: AspectOption.r3x2,
      description: 'Rich contrast, expressive shadows and refined documentary colour.',
      bestFor: 'Street photography, portraits and visual storytelling.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.classicRangefinder,
    ),
    const CameraProfile(
      id: 'leica_m10',
      manufacturer: CameraManufacturer.leica,
      modelName: 'Leica M10',
      shortModelName: 'M10',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Rangefinder',
      baseRendering: CameraBaseRendering(
        temperatureDelta: 3,
        contrastDelta: 0.04,
        highlightSoftnessDelta: 8,
      ),
      compatibleFilmIds: _leicaDigitalCore,
      defaultFilmId: 'de_standard_rich',
      recommendedFramePresetId: FramePreset.leicaMinimal,
      recommendedAspect: AspectOption.r3x2,
      description: 'Classic warm rangefinder tonality with gentle highlights.',
      bestFor: 'Reportage, travel and candid environmental portraits.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.classicRangefinder,
    ),
    const CameraProfile(
      id: 'leica_m11_mono',
      manufacturer: CameraManufacturer.leica,
      modelName: 'Leica M11 Monochrom',
      shortModelName: 'M11 MONO',
      category: CameraCategory.digital,
      filmFormatLabel: 'Dedicated Monochrome Style',
      baseRendering: CameraBaseRendering(
        clarityDelta: 12,
        sharpnessDelta: 10,
        grainScale: 0.9,
      ),
      compatibleFilmIds: _leicaMonoOnly,
      defaultFilmId: 'de_monochrome_detail',
      recommendedFramePresetId: FramePreset.leicaMonochrome,
      recommendedAspect: AspectOption.r3x2,
      monochromeOnly: true,
      description: 'Pure black-and-white photography with luminous tonal acuity.',
      bestFor: 'High-contrast street scenes, architecture and dramatic portraits.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.classicRangefinder,
    ),
    const CameraProfile(
      id: 'leica_q3',
      manufacturer: CameraManufacturer.leica,
      modelName: 'Leica Q3',
      shortModelName: 'Q3',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Compact',
      baseRendering: CameraBaseRendering(
        contrastDelta: 0.04,
        saturationDelta: 0.03,
        clarityDelta: 6,
      ),
      compatibleFilmIds: _leicaDigitalFull,
      defaultFilmId: 'de_street_depth',
      recommendedFramePresetId: FramePreset.leicaMinimal,
      recommendedAspect: AspectOption.r3x2,
      description: 'Crisp, effortless modern street look with rich micro-contrast.',
      bestFor: 'Everyday city walks, travel and environmental portraits.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.compactRangefinder,
    ),
    const CameraProfile(
      id: 'leica_q2',
      manufacturer: CameraManufacturer.leica,
      modelName: 'Leica Q2',
      shortModelName: 'Q2',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Compact',
      baseRendering: CameraBaseRendering(
        contrastDelta: 0.05,
        shadowToneDelta: -0.04,
      ),
      compatibleFilmIds: _leicaDigitalCore,
      defaultFilmId: 'de_standard_rich',
      recommendedFramePresetId: FramePreset.leicaMinimal,
      recommendedAspect: AspectOption.r3x2,
      description: 'Punchy, atmospheric contrast with deep blacks and crisp detail.',
      bestFor: 'Moody street photography and monochrome reportage.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.compactRangefinder,
    ),
    const CameraProfile(
      id: 'leica_sl3',
      manufacturer: CameraManufacturer.leica,
      modelName: 'Leica SL3',
      shortModelName: 'SL3',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Mirrorless',
      baseRendering: CameraBaseRendering(
        clarityDelta: 8,
        highlightSoftnessDelta: 6,
        grainScale: 0.75,
      ),
      compatibleFilmIds: _leicaDigitalFull,
      defaultFilmId: 'de_natural',
      recommendedFramePresetId: FramePreset.leicaMinimal,
      recommendedAspect: AspectOption.r3x2,
      description: 'Clean, authoritative editorial colour with neutral precision.',
      bestFor: 'Studio portraits, fashion and architectural documentation.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.slrMirrorless,
    ),
    const CameraProfile(
      id: 'leica_m6',
      manufacturer: CameraManufacturer.leica,
      modelName: 'Leica M6',
      shortModelName: 'M6',
      category: CameraCategory.analogue,
      filmFormatLabel: '35mm Analogue Film',
      baseRendering: CameraBaseRendering(
        highlightSoftnessDelta: 10,
        grainScale: 1.05,
      ),
      compatibleFilmIds: _film35mmStocks,
      defaultFilmId: 'an_portrait_400',
      recommendedFramePresetId: FramePreset.fujifilmDate,
      recommendedAspect: AspectOption.r3x2,
      description: 'Timeless 35mm film character paired with classic colour & B&W stocks.',
      bestFor: 'Analogue street photography, travel rolls and portraits.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.classicRangefinder,
    ),
    const CameraProfile(
      id: 'leica_m3',
      manufacturer: CameraManufacturer.leica,
      modelName: 'Leica M3',
      shortModelName: 'M3',
      category: CameraCategory.analogue,
      filmFormatLabel: '35mm Analogue Film',
      baseRendering: CameraBaseRendering(
        contrastDelta: 0.05,
        highlightSoftnessDelta: 12,
        grainScale: 1.15,
      ),
      compatibleFilmIds: _film35mmStocks,
      defaultFilmId: 'an_trix_400',
      recommendedFramePresetId: FramePreset.contactFilm,
      recommendedAspect: AspectOption.r3x2,
      description: 'Vintage 1950s photojournalism spirit — classic monochrome & 35mm film.',
      bestFor: 'Documentary black-and-white and candid storytelling.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.classicRangefinder,
    ),

    // ============================================================ HASSELBLAD (6)
    const CameraProfile(
      id: 'hassy_x2d100c',
      manufacturer: CameraManufacturer.hasselblad,
      modelName: 'Hasselblad X2D 100C',
      shortModelName: 'X2D 100C',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Medium-Format Style',
      baseRendering: CameraBaseRendering(
        highlightSoftnessDelta: 14,
        grainScale: 0.6,
      ),
      compatibleFilmIds: _hasselbladDigital,
      defaultFilmId: 'nd_natural',
      recommendedFramePresetId: FramePreset.hasselbladEditorial,
      recommendedAspect: AspectOption.r4x3,
      description: 'Natural colours, gentle tonal transitions and refined editorial photographs.',
      bestFor: 'Portraits, landscapes and architectural photography.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.mediumFormatModern,
    ),
    const CameraProfile(
      id: 'hassy_x1dii50c',
      manufacturer: CameraManufacturer.hasselblad,
      modelName: 'Hasselblad X1D II 50C',
      shortModelName: 'X1D II 50C',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Medium-Format Style',
      baseRendering: CameraBaseRendering(
        temperatureDelta: 3,
        highlightSoftnessDelta: 12,
        grainScale: 0.7,
      ),
      compatibleFilmIds: _hasselbladDigital,
      defaultFilmId: 'nd_portrait',
      recommendedFramePresetId: FramePreset.hasselbladEditorial,
      recommendedAspect: AspectOption.r4x3,
      description: 'Organic warmth, silky skin tones and calm gallery contrast.',
      bestFor: 'Natural-light portraits and quiet travel compositions.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.mediumFormatModern,
    ),
    const CameraProfile(
      id: 'hassy_907x',
      manufacturer: CameraManufacturer.hasselblad,
      modelName: 'Hasselblad 907X & CFV 100C',
      shortModelName: '907X CFV',
      category: CameraCategory.digital,
      filmFormatLabel: 'Digital Modular Style',
      baseRendering: CameraBaseRendering(
        highlightSoftnessDelta: 14,
        clarityDelta: 6,
        grainScale: 0.65,
      ),
      compatibleFilmIds: _hasselbladDigital,
      defaultFilmId: 'nd_editorial',
      recommendedFramePresetId: FramePreset.hasselbladEditorial,
      recommendedAspect: AspectOption.r4x3,
      description: 'Clean studio whites, sculpted tones and timeless modular craft.',
      bestFor: 'Editorial fashion, still life and deliberate compositions.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.modularBack,
    ),
    const CameraProfile(
      id: 'hassy_500cm',
      manufacturer: CameraManufacturer.hasselblad,
      modelName: 'Hasselblad 500C/M',
      shortModelName: '500C/M',
      category: CameraCategory.analogue,
      filmFormatLabel: '120 Medium-Format Film',
      baseRendering: CameraBaseRendering(
        highlightSoftnessDelta: 14,
        grainScale: 0.85,
      ),
      compatibleFilmIds: _film120Stocks,
      defaultFilmId: 'an_portrait_400',
      recommendedFramePresetId: FramePreset.hasselbladEditorial,
      recommendedAspect: AspectOption.r1x1,
      description: 'Iconic 6×6 square medium-format composition with 120 film stocks.',
      bestFor: 'Square portraits, fine-art studies and calm landscapes.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.mediumFormatCube,
    ),
    const CameraProfile(
      id: 'hassy_503cw',
      manufacturer: CameraManufacturer.hasselblad,
      modelName: 'Hasselblad 503CW',
      shortModelName: '503CW',
      category: CameraCategory.analogue,
      filmFormatLabel: '120 Medium-Format Film',
      baseRendering: CameraBaseRendering(
        highlightSoftnessDelta: 12,
        clarityDelta: 4,
        grainScale: 0.8,
      ),
      compatibleFilmIds: _film120Stocks,
      defaultFilmId: 'an_pro_400h',
      recommendedFramePresetId: FramePreset.hasselbladEditorial,
      recommendedAspect: AspectOption.r1x1,
      description: 'Refined square 120 film rendering with airy highlights and fine grain.',
      bestFor: 'Editorial portraiture, weddings and soft daylight scenes.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.mediumFormatCube,
    ),
    const CameraProfile(
      id: 'hassy_xpan',
      manufacturer: CameraManufacturer.hasselblad,
      modelName: 'Hasselblad XPan',
      shortModelName: 'XPan',
      category: CameraCategory.analogue,
      filmFormatLabel: '35mm Panoramic Film',
      baseRendering: CameraBaseRendering(
        contrastDelta: 0.04,
        highlightSoftnessDelta: 8,
        grainScale: 1.0,
      ),
      compatibleFilmIds: _film35mmStocks,
      defaultFilmId: 'an_tungsten_800',
      recommendedFramePresetId: FramePreset.hasselbladXpan,
      recommendedAspect: AspectOption.r65x24,
      description: 'Cinematic 65:24 panoramic framing inspired by dual-format rangefinders.',
      bestFor: 'Wide landscapes, cinema-frame street scenes and nightscapes.',
      disclaimerNote: _disclaimer,
      silhouette: CameraSilhouetteKind.panoramic,
    ),
  ]);

  static CameraProfile byId(String id) =>
      all.firstWhere((c) => c.id == id, orElse: () => all.first);

  static List<CameraProfile> forManufacturer(CameraManufacturer m) =>
      all.where((c) => c.manufacturer == m).toList(growable: false);
}
