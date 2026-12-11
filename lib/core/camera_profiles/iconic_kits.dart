import '../film/aspect.dart';
import 'camera_catalog.dart';
import 'camera_profile.dart';
import 'frame_preset.dart';

/// A curated, historically grounded photographic kit combining a camera body,
/// reference lens identity, compatible film stock or colour profile, native
/// photographic format, and recommended presentation frame.
///
/// Reference lens labels are descriptive heritage inspiration only and are
/// never written into EXIF hardware metadata.
class IconicKit {
  const IconicKit({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.cameraId,
    required this.referenceLens,
    required this.filmId,
    required this.filmDisplayName,
    required this.aspect,
    required this.framePresetId,
    required this.genre,
    required this.description,
  });

  final String id;
  final String title;
  final String subtitle;
  final String cameraId;
  final String referenceLens;
  final String filmId;
  final String filmDisplayName;
  final AspectOption aspect;
  final String framePresetId;
  final String genre;
  final String description;

  CameraProfile get camera => CameraCatalog.byId(cameraId);

  String get comboLine =>
      '${camera.modelName} · $referenceLens · $filmDisplayName';
}

/// Curated Iconic Kits accessible directly from the camera screen and
/// Camera Kits library. Every combination is verified for format and
/// mount compatibility.
class IconicKitCatalog {
  const IconicKitCatalog._();

  static const List<IconicKit> all = [
    // --- Priority Hasselblad 205FCC trio (Section 3 & Section 5) ---
    IconicKit(
      id: 'kit_the_editorial',
      title: 'The Editorial',
      subtitle: 'Refined 6×6 medium-format portraiture',
      cameraId: 'hassy_205fcc',
      referenceLens: 'Zeiss Planar 110mm f/2 FE-inspired',
      filmId: 'an_portrait_400',
      filmDisplayName: 'Portra 400',
      aspect: AspectOption.r1x1,
      framePresetId: FramePreset.hasselbladSquareFineArt,
      genre: 'Fashion & Editorial',
      description:
          'Hasselblad 205FCC paired with 6×6 square framing, warm skin tones and gentle highlight roll-off.',
    ),
    IconicKit(
      id: 'kit_205fcc_landscape',
      title: '205FCC Grand Colour',
      subtitle: 'Rich square landscapes & architecture',
      cameraId: 'hassy_205fcc',
      referenceLens: 'Zeiss Distagon 50mm f/2.8 FE-inspired',
      filmId: 'an_vivid_100',
      filmDisplayName: 'Kodak Ektar 100',
      aspect: AspectOption.r1x1,
      framePresetId: FramePreset.hasselbladSquareFineArt,
      genre: 'Landscape & Architecture',
      description:
          'Crisp wide-angle medium-format square composition with saturated skies and clean shadow separation.',
    ),
    IconicKit(
      id: 'kit_205fcc_bw',
      title: '205FCC Monochrome Portrait',
      subtitle: 'Classic 6×6 black-and-white studio look',
      cameraId: 'hassy_205fcc',
      referenceLens: 'Zeiss Planar 80mm f/2.8 FE-inspired',
      filmId: 'an_mono_400',
      filmDisplayName: 'Ilford HP5 Plus',
      aspect: AspectOption.r1x1,
      framePresetId: FramePreset.hasselbladSquareFineArt,
      genre: 'Portrait & Fine Art',
      description:
          'Expressive silver-gelatin tonal scale in classic square medium-format presentation.',
    ),

    // --- Section 5 Iconic Kits ---
    IconicKit(
      id: 'kit_fashion_portrait',
      title: 'The Fashion Portrait',
      subtitle: '6×7 editorial studio & location portraiture',
      cameraId: 'mamiya_rz67_proii',
      referenceLens: 'Sekor Z 110mm f/2.8-inspired',
      filmId: 'an_portrait_160',
      filmDisplayName: 'Portra 160',
      aspect: AspectOption.r6x7,
      framePresetId: FramePreset.mediumFormatWhite,
      genre: 'Fashion & Editorial',
      description:
          'Mamiya RZ67 Pro II 6×7 format with clean pastels, airy highlights and refined skin fidelity.',
    ),
    IconicKit(
      id: 'kit_the_romantic',
      title: 'The Romantic',
      subtitle: 'Soft, luminous 6×4.5 editorial warmth',
      cameraId: 'contax_645',
      referenceLens: 'Zeiss Planar 80mm f/2-inspired',
      filmId: 'an_portrait_400',
      filmDisplayName: 'Portra 400',
      aspect: AspectOption.r6x45,
      framePresetId: FramePreset.mediumFormatWhite,
      genre: 'Weddings & Portraits',
      description:
          'Contax 645 6×4.5 proportions with creamy highlights and glowing daylight skin tones.',
    ),
    IconicKit(
      id: 'kit_street_photographer',
      title: 'The Street Photographer',
      subtitle: '35mm rangefinder monochrome documentary',
      cameraId: 'leica_m6',
      referenceLens: 'Summicron-M 35mm f/2-inspired',
      filmId: 'an_trix_400',
      filmDisplayName: 'Kodak Tri-X 400',
      aspect: AspectOption.r3x2,
      framePresetId: FramePreset.leicaMinimal,
      genre: 'Street Photography',
      description:
          'Leica M6 paired with punchy black-and-white contrast, decisive grain and rangefinder framelines.',
    ),
    IconicKit(
      id: 'kit_everyday_memory',
      title: 'The Everyday Memory',
      subtitle: 'Golden-hour pocket 35mm point-and-shoot',
      cameraId: 'contax_t2',
      referenceLens: 'Fixed Sonnar 38mm f/2.8-inspired',
      filmId: 'an_golden_200',
      filmDisplayName: 'Kodak Gold 200',
      aspect: AspectOption.r3x2,
      framePresetId: FramePreset.fujifilmDate,
      genre: 'Everyday & Travel',
      description:
          'Contax T2 warmth, amber date back and effortless sunny afternoon nostalgia.',
    ),
    IconicKit(
      id: 'kit_cinematic_traveller',
      title: 'The Cinematic Traveller',
      subtitle: '65:24 panoramic tungsten night cinema',
      cameraId: 'hassy_xpan',
      referenceLens: 'Hasselblad 45mm f/4-inspired',
      filmId: 'an_tungsten_800',
      filmDisplayName: 'CineStill 800T',
      aspect: AspectOption.r65x24,
      framePresetId: FramePreset.hasselbladXpan,
      genre: 'Cinematic & Panoramic',
      description:
          'Hasselblad XPan wide frame with cool tungsten shadows and glowing highlight halation.',
    ),
    IconicKit(
      id: 'kit_classic_portrait',
      title: 'The Classic Portrait',
      subtitle: '6×7 medium-format SLR warmth',
      cameraId: 'pentax_67',
      referenceLens: 'SMC Takumar 105mm f/2.4-inspired',
      filmId: 'an_portrait_400',
      filmDisplayName: 'Portra 400',
      aspect: AspectOption.r6x7,
      framePresetId: FramePreset.mediumFormatWhite,
      genre: 'Portrait',
      description:
          'Pentax 67 environmental portraiture with organic grain and graceful highlight transitions.',
    ),
    IconicKit(
      id: 'kit_square_documentary',
      title: 'The Square Documentary',
      subtitle: 'Waist-level TLR monochrome storytelling',
      cameraId: 'rollei_28f',
      referenceLens: 'Fixed Zeiss Planar 80mm f/2.8-inspired',
      filmId: 'an_mono_400',
      filmDisplayName: 'Ilford HP5 Plus',
      aspect: AspectOption.r1x1,
      framePresetId: FramePreset.hasselbladSquareFineArt,
      genre: 'Documentary',
      description:
          'Rolleiflex 2.8F square composition with waist-level finder guides and classic B&W tonality.',
    ),
    IconicKit(
      id: 'kit_japanese_summer',
      title: 'The Japanese Summer',
      subtitle: 'Nostalgic everyday digital film compact',
      cameraId: 'fuji_x100vi',
      referenceLens: 'Fixed Fujinon 23mm f/2-inspired',
      filmId: 'jp_nostalgia_negative',
      filmDisplayName: 'Classic Negative',
      aspect: AspectOption.r3x2,
      framePresetId: FramePreset.fujifilmClassic,
      genre: 'Street & Travel',
      description:
          'Fujifilm X100VI with amber highlights, cool green shadows and timeless café-walk colour.',
    ),
    IconicKit(
      id: 'kit_grand_landscape',
      title: 'The Grand Landscape',
      subtitle: '6×9 Texas Leica vivid slide colour',
      cameraId: 'fuji_gw690iii',
      referenceLens: 'Fixed EBC Fujinon 90mm f/3.5-inspired',
      filmId: 'stock_fujifilm_velvia_50',
      filmDisplayName: 'Fujichrome Velvia 50',
      aspect: AspectOption.r6x9,
      framePresetId: FramePreset.mediumFormatWhite,
      genre: 'Landscape',
      description:
          'Fujifilm GW690 III expansive 6×9 frame paired with vivid slide-film saturation and micro-contrast.',
    ),
    IconicKit(
      id: 'kit_photojournalist',
      title: 'The Photojournalist',
      subtitle: 'Iconic 35mm SLR monochrome reportage',
      cameraId: 'nikon_f3',
      referenceLens: 'Nikkor 35mm f/2 AI-S-inspired',
      filmId: 'an_trix_400',
      filmDisplayName: 'Kodak Tri-X 400',
      aspect: AspectOption.r3x2,
      framePresetId: FramePreset.contactFilm,
      genre: 'Documentary',
      description:
          'Nikon F3 documentary aesthetic with crisp grain and bold monochrome shadow structure.',
    ),
    IconicKit(
      id: 'kit_family_album',
      title: 'The Family Album',
      subtitle: 'Weatherproof 90s pocket film memories',
      cameraId: 'olympus_mjuii',
      referenceLens: 'Fixed Zuiko 35mm f/2.8-inspired',
      filmId: 'an_golden_200',
      filmDisplayName: 'Kodak Gold 200',
      aspect: AspectOption.r3x2,
      framePresetId: FramePreset.fujifilmDate,
      genre: 'Everyday & Family',
      description:
          'Olympus Mju-II with warm sunny film tones and classic amber date-back stamp.',
    ),
    IconicKit(
      id: 'kit_half_frame_diary',
      title: 'The Half-Frame Diary',
      subtitle: 'Portrait-native 35mm half-frame notes',
      cameraId: 'olympus_pen_ft',
      referenceLens: 'G.Zuiko Auto-S 40mm f/1.4-inspired',
      filmId: 'an_everyday_400',
      filmDisplayName: 'Kodak Ultramax 400',
      aspect: AspectOption.rHalfFrame,
      framePresetId: FramePreset.halfFrameBorder,
      genre: 'Daily Diary',
      description:
          'Olympus PEN FT vertical half-frame proportions with punchy everyday colour negative rendering.',
    ),
    IconicKit(
      id: 'kit_instant_memory',
      title: 'The Instant Memory',
      subtitle: 'Folding SLR instant-print warmth',
      cameraId: 'polaroid_sx70',
      referenceLens: 'Fixed 116mm f/8 Glass-inspired',
      filmId: 'an_golden_200',
      filmDisplayName: 'Instant Warmth',
      aspect: AspectOption.rInstantSquare,
      framePresetId: FramePreset.instantPrint,
      genre: 'Instant Photography',
      description:
          'Polaroid SX-70 soft pastel highlights, gentle contrast and signature instant-print frame.',
    ),
    IconicKit(
      id: 'kit_imperfect_photograph',
      title: 'The Imperfect Photograph',
      subtitle: 'Dreamy 6×6 toy-camera vignette & character',
      cameraId: 'holga_120n',
      referenceLens: 'Fixed 60mm f/8 Plastic-inspired',
      filmId: 'an_portrait_400',
      filmDisplayName: 'Portra 400',
      aspect: AspectOption.r1x1,
      framePresetId: FramePreset.contactFilm,
      genre: 'Experimental',
      description:
          'Holga 120N soft corners, warm vignette and authentic lo-fi 120 square character without over-cooking exposure.',
    ),
  ];

  static IconicKit byId(String id) =>
      all.firstWhere((k) => k.id == id, orElse: () => all.first);
}
