import 'dart:math' as math;

/// Colour math for the STILL. engine.
///
/// Working space: linear-light Rec.709/sRGB primaries (float64 in Dart).
/// Input/output of the engine is display-referred sRGB (the platform camera
/// pipelines deliver sRGB JPEG/HEIF), so every transform linearises with the
/// exact sRGB EOTF, operates, and re-encodes with the inverse.
class ColorMath {
  const ColorMath._();

  static double srgbToLinear(double v) {
    if (v <= 0.04045) return v / 12.92;
    return math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  static double linearToSrgb(double v) {
    if (v <= 0.0031308) return v * 12.92;
    return 1.055 * math.pow(v, 1 / 2.4).toDouble() - 0.055;
  }

  static double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

  static double lerp(double a, double b, double t) => a + (b - a) * t;

  static double smoothstep(double e0, double e1, double x) {
    if (e1 == e0) return x < e0 ? 0 : 1;
    final t = clamp01((x - e0) / (e1 - e0));
    return t * t * (3 - 2 * t);
  }

  /// Rec.709 luminance of linear RGB.
  static double luminance(double r, double g, double b) =>
      0.2126 * r + 0.7152 * g + 0.0722 * b;

  // ---------------------------------------------------------------- OKLab
  /// Linear sRGB -> OKLab (Björn Ottosson, public domain).
  static List<double> linearToOklab(double r, double g, double b) {
    final l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b;
    final m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b;
    final s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b;
    final l_ = _cbrt(l), m_ = _cbrt(m), s_ = _cbrt(s);
    return [
      0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
      1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
      0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_,
    ];
  }

  static List<double> oklabToLinear(double L, double a, double b) {
    final l_ = L + 0.3963377774 * a + 0.2158037573 * b;
    final m_ = L - 0.1055613458 * a - 0.0638541728 * b;
    final s_ = L - 0.0894841775 * a - 1.2914855480 * b;
    final l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_;
    return [
      4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
      -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
      -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
    ];
  }

  static double _cbrt(double x) =>
      x < 0 ? -math.pow(-x, 1 / 3).toDouble() : math.pow(x, 1 / 3).toDouble();

  // ------------------------------------------------------ colour temperature
  /// Approximate linear-sRGB white point (r,g,b with g = 1) of a black-body at
  /// [kelvin] (Tanner Helland fit, adequate for 2000-12000 K).
  static List<double> kelvinToRgb(double kelvin) {
    final t = kelvin.clamp(1000.0, 40000.0) / 100.0;
    double r, g, b;
    if (t <= 66) {
      r = 255;
      g = 99.4708025861 * math.log(t) - 161.1195681661;
      b = t <= 19 ? 0 : 138.5177312231 * math.log(t - 10) - 305.0447927307;
    } else {
      r = 329.698727446 * math.pow(t - 60, -0.1332047592);
      g = 288.1221695283 * math.pow(t - 60, -0.0755148492);
      b = 255;
    }
    double f(double c) => srgbToLinear(clamp01(c / 255.0));
    return [f(r), f(g), f(b)];
  }

  /// Per-channel multipliers (linear) that shift an image from a neutral
  /// 6500 K reference towards "shot under [kelvin] light, rendered at 6500 K"
  /// — i.e. a *correction*. Lower kelvin value => image becomes cooler.
  /// Tint (-100 green … +100 magenta) scales the green channel.
  static List<double> whiteBalanceGains(double kelvin, double tint) {
    final w = kelvinToRgb(kelvin);
    final ref = kelvinToRgb(6500);
    var gr = ref[0] / w[0] * (w[1] / ref[1]);
    var gg = 1.0;
    var gb = ref[2] / w[2] * (w[1] / ref[1]);
    gg = 1.0 - tint / 100.0 * 0.25;
    // preserve luminance of white
    final n = luminance(gr, gg, gb);
    return [gr / n, gg / n, gb / n];
  }

  // -------------------------------------------------------------- matrices
  static List<double> mulMat3(List<double> m, double r, double g, double b) => [
        m[0] * r + m[1] * g + m[2] * b,
        m[3] * r + m[4] * g + m[5] * b,
        m[6] * r + m[7] * g + m[8] * b,
      ];

  static const List<double> identity3 = [1, 0, 0, 0, 1, 0, 0, 0, 1];

  /// Saturation matrix around Rec.709 luma.
  static List<double> saturationMatrix(double s) {
    const lr = 0.2126, lg = 0.7152, lb = 0.0722;
    final i = 1 - s;
    return [
      lr * i + s, lg * i, lb * i, //
      lr * i, lg * i + s, lb * i,
      lr * i, lg * i, lb * i + s,
    ];
  }
}
