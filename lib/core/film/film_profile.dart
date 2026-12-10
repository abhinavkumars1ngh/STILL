import '../color/color_math.dart';
import '../color/tone_curve.dart';

/// Selective hue adjustment, applied in OKLCH. [center] is the OKLCH hue angle
/// in degrees (red≈29, orange≈55, yellow≈110, green≈142, cyan≈195, blue≈264,
/// purple≈305, magenta≈350).
class HueBand {
  final double center;
  final double hueShift; // degrees
  final double satMul; // multiplier on chroma
  final double lightShift; // OKLab L offset (-0.1..0.1)
  const HueBand(this.center, {this.hueShift = 0, this.satMul = 1, this.lightShift = 0});

  Map<String, dynamic> toJson() =>
      {'c': center, 'h': hueShift, 's': satMul, 'l': lightShift};
}

/// Hue anchor constants for readability in the catalogue.
class Hue {
  static const red = 29.0, orange = 55.0, yellow = 110.0, green = 142.0;
  static const cyan = 195.0, blue = 264.0, purple = 305.0, magenta = 350.0;
}

/// A fully-specified, original colour rendering definition.
///
/// The colour part (everything except the spatial defaults) is baked into a
/// 33³ LUT by [ColorPipeline]; spatial defaults seed new recipes.
class FilmProfile {
  final String id;
  final String name;
  final String shortName;
  final String collection;
  final String inspiredBy; // documentation only
  final String description;
  final bool mono;

  /// Row-major 3x3 mixing matrix in linear light (rows normalised to 1).
  final List<double> matrix;
  final double saturation;
  final List<List<double>> curve; // master tone curve (encoded space)
  final List<List<double>>? curveR, curveG, curveB;
  final double satShadows, satMids, satHighs;
  final List<HueBand> bands;
  final double skinProtect; // 0..1
  final List<double> shadowTint; // encoded rgb offsets
  final List<double> highlightTint;
  final List<double> monoMix; // r,g,b weights (linear)
  final double wbBiasMired; // + = warmer
  final double highlightKnee; // linear knee for roll-off (1 = off)

  // Spatial defaults copied into new recipes (0..100 scales).
  final double grain, grainSize, halation, bloom, sharpness, clarity, vignette;
  final List<double> halationTint; // linear rgb

  const FilmProfile({
    required this.id,
    required this.name,
    required this.shortName,
    required this.collection,
    required this.inspiredBy,
    required this.description,
    this.mono = false,
    this.matrix = ColorMath.identity3,
    this.saturation = 1.0,
    this.curve = const [
      [0.0, 0.0],
      [1.0, 1.0]
    ],
    this.curveR,
    this.curveG,
    this.curveB,
    this.satShadows = 1.0,
    this.satMids = 1.0,
    this.satHighs = 1.0,
    this.bands = const [],
    this.skinProtect = 0.5,
    this.shadowTint = const [0, 0, 0],
    this.highlightTint = const [0, 0, 0],
    this.monoMix = const [0.2126, 0.7152, 0.0722],
    this.wbBiasMired = 0,
    this.highlightKnee = 1.0,
    this.grain = 10,
    this.grainSize = 30,
    this.halation = 0,
    this.bloom = 0,
    this.sharpness = 30,
    this.clarity = 0,
    this.vignette = 10,
    this.halationTint = const [1.0, 0.25, 0.05],
  });

  ToneCurve get masterCurve => ToneCurve.fromPoints(curve);
  ToneCurve? get redCurve => curveR == null ? null : ToneCurve.fromPoints(curveR!);
  ToneCurve? get greenCurve => curveG == null ? null : ToneCurve.fromPoints(curveG!);
  ToneCurve? get blueCurve => curveB == null ? null : ToneCurve.fromPoints(curveB!);

  /// Normalise each row of a 3x3 matrix to sum to 1 so neutral greys stay grey.
  static List<double> mx(List<double> m) {
    final out = List<double>.from(m);
    for (var r = 0; r < 3; r++) {
      final s = m[r * 3] + m[r * 3 + 1] + m[r * 3 + 2];
      for (var c = 0; c < 3; c++) {
        out[r * 3 + c] = m[r * 3 + c] / s;
      }
    }
    return out;
  }
}
