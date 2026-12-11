/// Output aspect ratios based on verified photographic image-gate dimensions
/// (long side : short side). Orientation follows the captured image unless
/// [preferPortrait] is true (e.g. half-frame 35mm).
enum AspectOption {
  r4x3('4:3', 4, 3, 'Native / 6×4.5'),
  r3x2('3:2', 3, 2, '35mm full-frame (36×24mm)'),
  r1x1('1:1', 1, 1, '6×6 square (56×56mm)'),
  r6x7('6:7', 70, 56, '6×7 medium format (70×56mm)'),
  r4x5('4:5', 5, 4, '4×5 large format (120×96mm)'),
  r16x9('16:9', 16, 9, 'Cinematic 16:9'),
  r65x24('65:24', 65, 24, 'XPan panoramic (65×24mm)'),
  rHalfFrame('Half-Frame', 24, 18, '35mm half-frame (24×18mm)', preferPortrait: true),
  r6x45('6×4.5', 56, 41.5, 'Medium format 6×4.5 (56×41.5mm)'),
  r6x8('6×8', 76, 56, 'Medium format 6×8 (76×56mm)'),
  r6x9('6×9', 84, 56, 'Medium format 6×9 (84×56mm)'),
  r6x12('6×12', 112, 56, 'Medium format 6×12 (112×56mm)'),
  r8x10('8×10', 254, 203, 'Large format 8×10 (254×203mm)'),
  rInstantSquare('Polaroid', 79, 79, 'Polaroid square (79×79mm)'),
  rInstaxMini('Instax Mini', 62, 46, 'Instax Mini (62×46mm)', preferPortrait: true),
  rInstaxWide('Instax Wide', 99, 62, 'Instax Wide (99×62mm)'),
  rSpectra('Spectra', 92, 73, 'Polaroid Spectra (92×73mm)');

  final String label;
  final double long; // long-side gate dimension (mm or ratio units)
  final double short; // short-side gate dimension
  final String subtitle;
  final bool preferPortrait;

  const AspectOption(
    this.label,
    this.long,
    this.short,
    this.subtitle, {
    this.preferPortrait = false,
  });

  double get ratio => long / short; // >= 1

  static AspectOption fromId(String? id) => AspectOption.values
      .firstWhere((a) => a.name == id, orElse: () => AspectOption.r4x3);

  /// Largest centred crop (x, y, w, h in pixels) of a [srcW]x[srcH] image with
  /// this aspect. Never upscales.
  ({int x, int y, int w, int h}) cropRect(int srcW, int srcH) {
    final landscape = srcW >= srcH;
    final target = landscape ? ratio : 1 / ratio; // w/h
    final srcRatio = srcW / srcH;
    int w = srcW, h = srcH;
    if ((srcRatio - target).abs() < 1e-4) {
      return (x: 0, y: 0, w: srcW, h: srcH);
    }
    if (srcRatio > target) {
      w = (srcH * target).round();
    } else {
      h = (srcW / target).round();
    }
    w = w.clamp(1, srcW);
    h = h.clamp(1, srcH);
    return (x: (srcW - w) ~/ 2, y: (srcH - h) ~/ 2, w: w, h: h);
  }
}
