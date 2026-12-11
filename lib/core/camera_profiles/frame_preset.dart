import '../frame/frame_settings.dart';
import 'camera_profile.dart';

/// Named frame presets covering all camera families and photographic traditions.
class FramePreset {
  final String id;
  final String name;
  final String subtitle;
  final FrameSettings settings;

  const FramePreset({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.settings,
  });

  static const String none = 'none';
  static const String dateStampOnly = 'date_stamp_only';
  static const String fujifilmClassic = 'fujifilm_classic';
  static const String fujifilmDate = 'fujifilm_date';
  static const String leicaMinimal = 'leica_minimal';
  static const String leicaMonochrome = 'leica_monochrome';
  static const String hasselbladEditorial = 'hasselblad_editorial';
  static const String hasselbladSquareFineArt = 'hasselblad_square_fine_art';
  static const String hasselbladXpan = 'hasselblad_xpan';
  static const String mediumFormatWhite = 'medium_format_white';
  static const String halfFrameBorder = 'half_frame_border';
  static const String largeFormatGallery = 'large_format_gallery';
  static const String contactFilm = 'contact_film';
  static const String instantPrint = 'instant_print';

  static final List<FramePreset> all = List.unmodifiable([
    const FramePreset(
      id: none,
      name: 'No Frame',
      subtitle: 'Clean edge-to-edge photograph',
      settings: FrameSettings(style: FrameStyle.clean),
    ),
    const FramePreset(
      id: dateStampOnly,
      name: 'Date Stamp Only',
      subtitle: 'Classic orange quartz date imprint',
      settings: FrameSettings(
        style: FrameStyle.analogueDateBack,
        stamp: DateStampSettings(enabled: true, format: StampFormat.ymd2),
      ),
    ),
    const FramePreset(
      id: fujifilmClassic,
      name: 'Fujifilm White Frame',
      subtitle: 'Ivory border with style badge, date & exposure',
      settings: FrameSettings(
        style: FrameStyle.nordicSignature,
        signature: 'STILL.',
        font: FrameFont.sans,
        showDate: true,
        showExposure: true,
        showRecipe: true,
      ),
    ),
    const FramePreset(
      id: fujifilmDate,
      name: 'Classic Date & Border',
      subtitle: 'White border + classic orange quartz date back',
      settings: FrameSettings(
        style: FrameStyle.nordicSignature,
        signature: 'STILL.',
        font: FrameFont.sans,
        showDate: true,
        showExposure: true,
        stamp: DateStampSettings(enabled: true, format: StampFormat.ymd2),
      ),
    ),
    const FramePreset(
      id: leicaMinimal,
      name: 'Minimal Rangefinder',
      subtitle: 'Minimal ivory border & refined serif typography',
      settings: FrameSettings(
        style: FrameStyle.nordicSignature,
        signature: 'STILL.',
        font: FrameFont.serif,
        backgroundColor: 0xFFEAE6DC,
        showDate: true,
        showExposure: true,
      ),
    ),
    const FramePreset(
      id: leicaMonochrome,
      name: 'Monochrome Dark Border',
      subtitle: 'Matte black border tailored for black-and-white',
      settings: FrameSettings(
        style: FrameStyle.nordicSignature,
        signature: 'STILL.',
        font: FrameFont.serif,
        backgroundColor: 0xFF141412,
        textColor: 0xFFEAE6DC,
        showDate: true,
        showExposure: true,
      ),
    ),
    const FramePreset(
      id: hasselbladEditorial,
      name: 'Hasselblad Editorial',
      subtitle: 'Refined white editorial border with generous bottom margin',
      settings: FrameSettings(
        style: FrameStyle.nordicSignature,
        signature: 'STILL.',
        font: FrameFont.serif,
        borderScale: 1.15,
        backgroundColor: 0xFFF7F5F0,
        showDate: true,
        showExposure: true,
      ),
    ),
    const FramePreset(
      id: hasselbladSquareFineArt,
      name: 'Square Fine-Art',
      subtitle: 'Museum-style square medium-format matte presentation',
      settings: FrameSettings(
        style: FrameStyle.editorial,
        signature: 'STILL.',
        font: FrameFont.serif,
        borderScale: 1.25,
        backgroundColor: 0xFFF5F2EA,
        showDate: true,
        showExposure: true,
        showRecipe: true,
      ),
    ),
    const FramePreset(
      id: mediumFormatWhite,
      name: 'Medium-Format White',
      subtitle: 'Classic 120 gallery white border with clean metadata',
      settings: FrameSettings(
        style: FrameStyle.nordicSignature,
        signature: 'STILL.',
        font: FrameFont.serif,
        borderScale: 1.12,
        backgroundColor: 0xFFF8F6F1,
        showDate: true,
        showExposure: true,
        showRecipe: true,
      ),
    ),
    const FramePreset(
      id: hasselbladXpan,
      name: 'Panoramic Editorial',
      subtitle: 'Black film border framed for panoramic 65:24 captures',
      settings: FrameSettings(
        style: FrameStyle.contactSheet,
        signature: 'STILL.',
        font: FrameFont.mono,
        filmEdge: true,
        showDate: true,
        showExposure: true,
        showRecipe: true,
      ),
    ),
    const FramePreset(
      id: halfFrameBorder,
      name: 'Half-Frame Film Strip',
      subtitle: 'Compact dark rebate with consecutive frame numbering',
      settings: FrameSettings(
        style: FrameStyle.contactSheet,
        signature: 'STILL.',
        font: FrameFont.mono,
        borderScale: 0.9,
        filmEdge: true,
        showDate: true,
        showExposure: false,
        showRecipe: true,
      ),
    ),
    const FramePreset(
      id: largeFormatGallery,
      name: 'Large-Format Gallery',
      subtitle: 'Generous archival off-white mat for 4×5 sheet film',
      settings: FrameSettings(
        style: FrameStyle.editorial,
        signature: 'STILL.',
        font: FrameFont.serif,
        borderScale: 1.35,
        backgroundColor: 0xFFEFECE4,
        showDate: true,
        showExposure: true,
        showRecipe: true,
      ),
    ),
    const FramePreset(
      id: contactFilm,
      name: 'Black Negative Border',
      subtitle: '35mm contact-sheet border with frame number & rebate',
      settings: FrameSettings(
        style: FrameStyle.contactSheet,
        signature: 'STILL.',
        font: FrameFont.mono,
        filmEdge: true,
        showDate: true,
        showExposure: true,
        showRecipe: true,
      ),
    ),
    const FramePreset(
      id: instantPrint,
      name: 'Instant Photograph',
      subtitle: 'Warm paper print proportions with caption margin',
      settings: FrameSettings(
        style: FrameStyle.instantPrint,
        signature: 'STILL.',
        font: FrameFont.serif,
        showDate: true,
      ),
    ),
  ]);

  static FramePreset byId(String id) =>
      all.firstWhere((p) => p.id == id, orElse: () => all.first);

  /// Resolves the recommended [FrameSettings] for [camera], preserving the
  /// user's default signature and annotating the camera-inspired style label.
  static FrameSettings recommendedFor(
    CameraProfile camera, {
    String signature = 'STILL.',
  }) {
    final base = byId(camera.recommendedFramePresetId).settings;
    return base.copyWith(
      signature: signature.isEmpty ? 'STILL.' : signature,
      styleLabel: camera.frameStyleLabel,
    );
  }
}
