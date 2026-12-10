import 'dart:typed_data';

/// Computes lightweight live-viewfinder overlays from the ~10 Hz native luma
/// stream (≤ 160×213 bytes): 64-bin luminance histogram, highlight zebra mask,
/// and Sobel edge focus-peaking mask.
class FrameAnalysisResult {
  final int width;
  final int height;
  final Float32List histogram; // 64 bins, normalised 0..1
  final double clippedHighlights; // fraction >= threshold
  final double crushedShadows; // fraction <= 8
  final Uint8List? zebraMask; // 0 or 255 per analysis pixel
  final Uint8List? peakingMask; // 0..255 edge strength

  const FrameAnalysisResult({
    required this.width,
    required this.height,
    required this.histogram,
    required this.clippedHighlights,
    required this.crushedShadows,
    this.zebraMask,
    this.peakingMask,
  });
}

class FrameAnalyzer {
  const FrameAnalyzer._();

  static FrameAnalysisResult analyze({
    required Uint8List luma,
    required int width,
    required int height,
    bool computeZebra = false,
    int zebraThreshold = 242, // ~95% IRE
    bool computePeaking = false,
    int peakingThreshold = 42,
  }) {
    final n = width * height;
    final bins = Float32List(64);
    if (n == 0 || luma.length < n) {
      return FrameAnalysisResult(
        width: width,
        height: height,
        histogram: bins,
        clippedHighlights: 0,
        crushedShadows: 0,
      );
    }

    var highCount = 0;
    var lowCount = 0;
    final zebra = computeZebra ? Uint8List(n) : null;

    for (var i = 0; i < n; i++) {
      final y = luma[i];
      bins[y >> 2] += 1;
      if (y >= zebraThreshold) {
        highCount++;
        if (zebra != null) zebra[i] = 255;
      } else if (y <= 8) {
        lowCount++;
      }
    }

    var maxBin = 1.0;
    for (var i = 0; i < 64; i++) {
      if (bins[i] > maxBin) maxBin = bins[i];
    }
    for (var i = 0; i < 64; i++) {
      bins[i] /= maxBin;
    }

    Uint8List? peaking;
    if (computePeaking && width >= 3 && height >= 3) {
      peaking = Uint8List(n);
      for (var y = 1; y < height - 1; y++) {
        final row = y * width;
        final up = row - width;
        final dn = row + width;
        for (var x = 1; x < width - 1; x++) {
          final gx = -luma[up + x - 1] +
              luma[up + x + 1] -
              2 * luma[row + x - 1] +
              2 * luma[row + x + 1] -
              luma[dn + x - 1] +
              luma[dn + x + 1];
          final gy = -luma[up + x - 1] -
              2 * luma[up + x] -
              luma[up + x + 1] +
              luma[dn + x - 1] +
              2 * luma[dn + x] +
              luma[dn + x + 1];
          final mag = (gx.abs() + gy.abs()) >> 2;
          if (mag >= peakingThreshold) {
            peaking[row + x] = mag > 255 ? 255 : mag;
          }
        }
      }
    }

    return FrameAnalysisResult(
      width: width,
      height: height,
      histogram: bins,
      clippedHighlights: highCount / n,
      crushedShadows: lowCount / n,
      zebraMask: zebra,
      peakingMask: peaking,
    );
  }
}
