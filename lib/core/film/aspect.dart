/// Output aspect ratios (long side : short side). Orientation follows the
/// captured image (portrait stays portrait).
enum AspectOption {
  r4x3('4:3', 4, 3, 'Native / classic'),
  r3x2('3:2', 3, 2, '35mm'),
  r1x1('1:1', 1, 1, 'Square'),
  r6x7('6:7', 7, 6, 'Medium-format-inspired'),
  r4x5('4:5', 5, 4, 'Portrait'),
  r16x9('16:9', 16, 9, 'Cinematic'),
  r65x24('65:24', 65, 24, 'Panoramic');

  final String label;
  final double long; // long-side units
  final double short; // short-side units
  final String subtitle;
  const AspectOption(this.label, this.long, this.short, this.subtitle);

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
