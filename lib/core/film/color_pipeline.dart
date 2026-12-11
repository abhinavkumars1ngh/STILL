import 'dart:math' as math;

import '../color/color_math.dart';
import '../color/lut3d.dart';
import '../color/tone_curve.dart';
import 'film_profile.dart';
import 'recipe.dart';
import 'development.dart';

/// Per-pixel colour pipeline for one (profile, recipe) pair.
///
/// Stages (all float64):
/// 1. sRGB decode → linear Rec.709 working space
/// 2. exposure gain, white balance (temperature/tint/shift/profile bias)
/// 3. profile channel-mixing matrix (or monochrome channel mixer)
/// 4. highlight roll-off (soft-knee shoulder, white-point normalised)
/// 5. sRGB encode; master + per-channel RGB curves; contrast S-curve; highlight/
///    shadow tone; black level
/// 6. OKLCH: global/luminance-dependent saturation, selective hue bands, with
///    skin-tone preservation and gamut-safe chroma reduction
/// 7. split-toning, intensity blend with the untouched input
///
/// Because every stage is a point operation, the whole chain is baked into a
/// 33³ LUT that the GPU preview and the full-resolution CPU path share.
class ColorPipeline {
  final FilmProfile profile;
  final FilmRecipe recipe;

  late final ToneCurve _master;
  late final ToneCurve? _cr, _cg, _cb;
  late final List<double> _masterTable;
  late final List<double> _gains;
  late final double _expGain;
  late final double _knee;
  late final double _shoulderNorm;
  late final double _contrastK;
  late final double _blackLift;
  late final double _satGlobal;

  ColorPipeline(this.profile, this.recipe) {
    _master = profile.masterCurve;
    _cr = profile.redCurve;
    _cg = profile.greenCurve;
    _cb = profile.blueCurve;
    _masterTable = _master.toTable(1024);

    _expGain = math.pow(2, recipe.exposure).toDouble();

    // White balance: temperature slider + profile bias + amber/blue shift in
    // mired (1 step = 5 mired), applied about 6500 K.
    final mired = 1e6 / 6500.0 -
        recipe.temperature * 0.6 -
        profile.wbBiasMired * 0.6 -
        recipe.wbShiftAB * 5.0;
    final kelvin = 1e6 / math.max(mired, 30.0);
    final tint = recipe.tint + recipe.wbShiftGM * 11.0;
    _gains = ColorMath.whiteBalanceGains(kelvin, tint.clamp(-100.0, 100.0).toDouble());

    final soft = recipe.highlightSoftness / 100.0;
    _knee = math.min(profile.highlightKnee, 1.0 - soft * 0.5).clamp(0.3, 1.0).toDouble();
    _shoulderNorm = _knee >= 0.999 ? 1.0 : _shoulder(_expGain);

    _contrastK = recipe.contrast * 0.6;
    _blackLift = recipe.blackLevel / 100.0 * 0.08;
    _satGlobal = (profile.saturation * (1 + recipe.saturation))
        .clamp(0.0, 2.5)
        .toDouble();
  }

  double _shoulder(double v) {
    if (_knee >= 0.999 || v <= _knee) return v;
    final range = 1.0 - _knee;
    return _knee + range * _tanh((v - _knee) / range);
  }

  static double _tanh(double x) {
    if (x > 20) return 1;
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }

  /// Maps display-referred sRGB [0,1] -> display-referred sRGB [0,1].
  List<double> apply(double ir, double ig, double ib) {
    // 1. linearise
    var r = ColorMath.srgbToLinear(ir);
    var g = ColorMath.srgbToLinear(ig);
    var b = ColorMath.srgbToLinear(ib);

    // 2. exposure + WB
    r *= _expGain * _gains[0];
    g *= _expGain * _gains[1];
    b *= _expGain * _gains[2];

    // 3. matrix / mono mixer
    if (profile.mono) {
      final w = profile.monoMix;
      final sum = w[0] + w[1] + w[2];
      final y = (w[0] * r + w[1] * g + w[2] * b) / sum;
      r = g = b = y;
    } else {
      final m = ColorMath.mulMat3(profile.matrix, r, g, b);
      r = m[0];
      g = m[1];
      b = m[2];
    }

    // 4. highlight roll-off
    if (_knee < 0.999) {
      r = _shoulder(r) / _shoulderNorm;
      g = _shoulder(g) / _shoulderNorm;
      b = _shoulder(b) / _shoulderNorm;
    }

    // 5. encode + curves
    var er = ColorMath.linearToSrgb(ColorMath.clamp01(r));
    var eg = ColorMath.linearToSrgb(ColorMath.clamp01(g));
    var eb = ColorMath.linearToSrgb(ColorMath.clamp01(b));

    er = _curve(er, _cr);
    eg = _curve(eg, _cg);
    eb = _curve(eb, _cb);

    er = _tone(er);
    eg = _tone(eg);
    eb = _tone(eb);

    double outR = er, outG = eg, outB = eb;

    if (!profile.mono) {
      // 6. OKLCH adjustments
      final lin = [
        ColorMath.srgbToLinear(er),
        ColorMath.srgbToLinear(eg),
        ColorMath.srgbToLinear(eb),
      ];
      final lab = ColorMath.linearToOklab(lin[0], lin[1], lin[2]);
      final L = lab[0];
      var C = math.sqrt(lab[1] * lab[1] + lab[2] * lab[2]);
      var h = math.atan2(lab[2], lab[1]) * 180 / math.pi;
      if (h < 0) h += 360;

      // luminance-dependent saturation
      final lumSat = _lumSat(L);
      final c1 = C * _satGlobal * lumSat;

      // selective hue
      var dh = 0.0, sMul = 1.0, dL = 0.0;
      for (final band in profile.bands) {
        final w = _bandWeight(h, band.center);
        if (w <= 0) continue;
        dh += band.hueShift * w;
        sMul *= 1 + (band.satMul - 1) * w;
        dL += band.lightShift * w;
      }
      var c2 = c1 * sMul;
      var h2 = h + dh;
      var l2 = L + dL * math.min(1.0, C / 0.12);

      // skin-tone preservation: pull band/hue edits back towards the
      // saturation-only result where the colour looks like skin.
      final skin = profile.skinProtect * _skinWeight(h, C);
      if (skin > 0) {
        c2 = ColorMath.lerp(c2, c1, skin);
        h2 = ColorMath.lerp(h2, h, skin);
        l2 = ColorMath.lerp(l2, L, skin);
      }

      final hr = h2 * math.pi / 180;
      final res = _gamutSafe(l2, c2, hr);
      outR = ColorMath.linearToSrgb(res[0]);
      outG = ColorMath.linearToSrgb(res[1]);
      outB = ColorMath.linearToSrgb(res[2]);
    }

    // 7. split toning
    final luma = 0.2126 * outR + 0.7152 * outG + 0.0722 * outB;
    final ws = math.pow(1 - luma, 2).toDouble();
    final wh = math.pow(luma, 2).toDouble();
    outR += profile.shadowTint[0] * ws + profile.highlightTint[0] * wh;
    outG += profile.shadowTint[1] * ws + profile.highlightTint[1] * wh;
    outB += profile.shadowTint[2] * ws + profile.highlightTint[2] * wh;

    final development=Development.allowed(profile.id).contains(recipe.development)?recipe.development:'normal';
    if(development.startsWith('push')||development.startsWith('pull')) {
      final amount=(development.endsWith('2')?2.0:1.0)*(development.startsWith('push')?1:-1);
      double develop(double x)=>(.5+(x-.5)*(1+amount*.14)-amount*.015).clamp(0,1);
      outR=develop(outR);outG=develop(outG);outB=develop(outB);
    } else if(development=='cross') {
      outR=math.pow(outR.clamp(0,1),.82).toDouble();outG=math.pow(outG.clamp(0,1),1.12).toDouble();outB=outB*.88+.045;
    } else if(development=='bleach') {
      final grey=outR*.2126+outG*.7152+outB*.0722;
      outR=(outR*.55+grey*.45-.5)*1.22+.5;
      outG=(outG*.55+grey*.45-.5)*1.22+.5;
      outB=(outB*.55+grey*.45-.5)*1.22+.5;
    } else if(development=='redscale') {
      final grey=outR*.45+outG*.4+outB*.15;
      outR=grey*1.15;outG=grey*.72;outB=grey*.28;
    }
    // intensity blend with the untouched input
    final k = recipe.intensity;
    outR = ColorMath.clamp01(ColorMath.lerp(ir, outR, k));
    outG = ColorMath.clamp01(ColorMath.lerp(ig, outG, k));
    outB = ColorMath.clamp01(ColorMath.lerp(ib, outB, k));
    if(profile.mono) {final grey=outR*.2126+outG*.7152+outB*.0722;outR=outG=outB=grey;}
    return [outR, outG, outB];
  }

  double _curve(double v, ToneCurve? c) {
    if (c == null) return v;
    return ColorMath.clamp01(c.eval(v));
  }

  double _tone(double v) {
    // master film curve (table lookup with linear interpolation)
    var x = ColorMath.clamp01(v);
    final f = x * 1023;
    final i = f.floor().clamp(0, 1022);
    final t = f - i;
    var y = _masterTable[i] + (_masterTable[i + 1] - _masterTable[i]) * t;

    // contrast S-curve (monotone while |k| < 1)
    if (_contrastK != 0) {
      y = y - _contrastK * math.sin(2 * math.pi * y) / (2 * math.pi);
    }
    // highlight / shadow tone bumps (zero at 0, 0.5 and 1)
    if (recipe.highlightTone != 0 && y > 0.5) {
      final t2 = (y - 0.5) / 0.5;
      y -= recipe.highlightTone * 0.12 * 4 * t2 * (1 - t2);
    }
    if (recipe.shadowTone != 0 && y < 0.5) {
      final t2 = y / 0.5;
      y += recipe.shadowTone * 0.12 * 4 * t2 * (1 - t2);
    }
    if (_blackLift != 0) {
      y = _blackLift + y * (1 - _blackLift);
      if (_blackLift < 0) y = (y - 0.0).clamp(0.0, 1.0).toDouble();
    }
    return ColorMath.clamp01(y);
  }

  double _lumSat(double L) {
    // piecewise-smooth interpolation shadows(L<0.3) → mids(0.5) → highs(L>0.8)
    if (L < 0.5) {
      final t = ColorMath.smoothstep(0.15, 0.5, L);
      return ColorMath.lerp(profile.satShadows, profile.satMids, t);
    }
    final t = ColorMath.smoothstep(0.5, 0.9, L);
    return ColorMath.lerp(profile.satMids, profile.satHighs, t);
  }

  static double _bandWeight(double h, double center) {
    var d = (h - center).abs();
    if (d > 180) d = 360 - d;
    const width = 48.0;
    if (d >= width) return 0;
    final t = d / width;
    return 0.5 * (1 + math.cos(math.pi * t)); // raised cosine
  }

  /// Skin hue window in OKLCH (≈ 30°–75°) at moderate chroma.
  static double _skinWeight(double h, double C) {
    var d = (h - 50).abs();
    if (d > 180) d = 360 - d;
    final hw = 1 - ColorMath.smoothstep(18, 34, d);
    final cw = ColorMath.smoothstep(0.02, 0.05, C) * (1 - ColorMath.smoothstep(0.12, 0.2, C));
    return hw * cw;
  }

  /// OKLCH → linear sRGB, reducing chroma (never clipping hue) when out of gamut.
  static List<double> _gamutSafe(double L, double C, double hr) {
    final ca = math.cos(hr), sa = math.sin(hr);
    List<double> conv(double c) => ColorMath.oklabToLinear(L, c * ca, c * sa);
    bool inGamut(List<double> v) =>
        v[0] >= -0.0005 && v[0] <= 1.0005 && v[1] >= -0.0005 && v[1] <= 1.0005 &&
        v[2] >= -0.0005 && v[2] <= 1.0005;
    var rgb = conv(C);
    if (inGamut(rgb)) return [for (final v in rgb) ColorMath.clamp01(v)];
    var lo = 0.0, hi = C;
    for (var i = 0; i < 9; i++) {
      final mid = (lo + hi) / 2;
      if (inGamut(conv(mid))) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    rgb = conv(lo);
    return [for (final v in rgb) ColorMath.clamp01(v)];
  }

  /// Bakes the pipeline into a 3D LUT of [size]³.
  Lut3D bake([int size = 33]) =>
      Lut3D.generate(size, apply, title: '${recipe.name} (${profile.name})');
}

/// Memoising LUT baker.
class LutBaker {
  final Map<String, Lut3D> _cache = {};
  static const int maxEntries = 24;

  Lut3D bake(FilmRecipe recipe, {int size = 33}) {
    final key = '$size|${recipe.colorKey}';
    final hit = _cache.remove(key);
    if (hit != null) {
      _cache[key] = hit;
      return hit;
    }
    final lut = ColorPipeline(recipe.profile, recipe).bake(size);
    _cache[key] = lut;
    if (_cache.length > maxEntries) _cache.remove(_cache.keys.first);
    return lut;
  }
}
