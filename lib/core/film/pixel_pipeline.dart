import 'dart:math' as math;
import 'dart:typed_data';

import '../color/lut3d.dart';
import 'recipe.dart';
import 'development.dart';
import '../lenses/optical_settings.dart';
import '../lenses/optical_pipeline.dart';

/// Vignette parameters shared by the GPU preview (`setLut`) and this CPU path.
class VignetteParams {
  final double strength; // 0..1
  final double feather; // 0..1
  const VignetteParams(this.strength, this.feather);

  factory VignetteParams.fromRecipe(FilmRecipe r) => VignetteParams(
    (r.vignette / 100.0 * 0.6).clamp(0.0, 0.8).toDouble(),
    0.5,
  );

  /// Gain at normalised image coordinates u,v ∈ [0,1] (see NATIVE_CONTRACT.md).
  double gain(double u, double v) {
    if (strength <= 0) return 1.0;
    final x = (u - 0.5) * 2, y = (v - 0.5) * 2;
    final r = math.sqrt(x * x + y * y) / math.sqrt2;
    final edge0 = 0.9 * (1 - feather);
    final t = ((r - edge0) / (1 - edge0)).clamp(0.0, 1.0).toDouble();
    final s = t * t * (3 - 2 * t);
    return 1 - strength * s;
  }
}

/// Serialisable job for the background isolate. `rgba` holds the full
/// upright source image (RGBA8888, straight alpha, sRGB).
class PixelJob {
  final OpticalSettings optics;
  final Uint8List rgba;
  final int width, height;
  final int cropX, cropY, cropW, cropH;
  final int lutSize;
  final Float32List lutData;
  final double vignette, vignetteFeather;
  final double grain, grainSize, halation, bloom, sharpness, clarity;
  final List<double> halationTint;
  final bool colourGrain;
  final int seed;
  final double
  qualityScale; // 1 = full quality; <1 skips expensive stages under thermal stress

  const PixelJob({
    this.optics = const OpticalSettings(),
    required this.rgba,
    required this.width,
    required this.height,
    required this.cropX,
    required this.cropY,
    required this.cropW,
    required this.cropH,
    required this.lutSize,
    required this.lutData,
    required this.vignette,
    required this.vignetteFeather,
    required this.grain,
    required this.grainSize,
    required this.halation,
    required this.bloom,
    required this.sharpness,
    required this.clarity,
    required this.halationTint,
    required this.colourGrain,
    required this.seed,
    this.qualityScale = 1.0,
  });

  factory PixelJob.build({
    required Uint8List rgba,
    required int width,
    required int height,
    required ({int x, int y, int w, int h}) crop,
    required Lut3D lut,
    required FilmRecipe recipe,
    int seed = 1,
    double qualityScale = 1.0,
  }) {
    final v = VignetteParams.fromRecipe(recipe);
    return PixelJob(
      optics: recipe.optics,
      rgba: rgba,
      width: width,
      height: height,
      cropX: crop.x,
      cropY: crop.y,
      cropW: crop.w,
      cropH: crop.h,
      lutSize: lut.size,
      lutData: lut.data,
      vignette: v.strength,
      vignetteFeather: v.feather,
      grain:
          (recipe.grain *
                  (Development.allowed(
                        recipe.baseProfileId,
                      ).contains(recipe.development)
                      ? switch (recipe.development) {
                          'push1' => 1.2,
                          'push2' => 1.45,
                          'pull1' => .85,
                          'pull2' => .7,
                          _ => 1.0,
                        }
                      : 1.0))
              .clamp(0, 100),
      grainSize: recipe.grainSize,
      halation: recipe.halation,
      bloom: recipe.bloom,
      sharpness: recipe.sharpness,
      clarity: recipe.clarity,
      halationTint: recipe.profile.halationTint,
      colourGrain: !recipe.profile.mono,
      seed: seed,
      qualityScale: qualityScale,
    );
  }
}

/// Entry point for `Isolate.run`. Returns cropped RGBA8888 ([cropW]×[cropH]).
Uint8List runPixelJob(PixelJob job) => PixelPipeline(job).run();

class PixelPipeline {
  final PixelJob j;
  PixelPipeline(this.j);

  Uint8List run() {
    final w = j.cropW, h = j.cropH;
    final out = Uint8List(w * h * 4);
    _lutAndVignette(out);

    final longSide = math.max(w, h);
    final doHalo =
        j.qualityScale > 0.5 &&
        (j.halation > 0 || j.bloom > 0 || j.clarity != 0);
    if (doHalo) _lowFrequencyEffects(out, w, h, longSide);
    if (j.sharpness > 0 || j.grain > 0) _sharpenAndGrain(out, w, h, longSide);
    final rendered = OpticalPipeline.apply(out, w, h, j.optics);
    if (!j.colourGrain) {
      for (var i = 0; i < rendered.length; i += 4) {
        final grey =
            (rendered[i] * .2126 +
                    rendered[i + 1] * .7152 +
                    rendered[i + 2] * .0722)
                .round();
        rendered[i] = rendered[i + 1] = rendered[i + 2] = grey;
      }
    }
    return rendered;
  }

  // ------------------------------------------------------------- pass 1
  void _lutAndVignette(Uint8List out) {
    final src = j.rgba;
    final size = j.lutSize;
    final s = size - 1;
    final lut = j.lutData;
    final W = j.width, H = j.height;
    final vig = VignetteParams(j.vignette, j.vignetteFeather);
    final useVig = j.vignette > 0;
    final dR = 3, dG = size * 3, dB = size * size * 3;
    var o = 0;
    for (var y = 0; y < j.cropH; y++) {
      final sy = j.cropY + y;
      final v = (sy + 0.5) / H;
      var si = (sy * W + j.cropX) * 4;
      for (var x = 0; x < j.cropW; x++) {
        final fr = src[si] * (s / 255.0);
        final fg = src[si + 1] * (s / 255.0);
        final fb = src[si + 2] * (s / 255.0);
        var r0 = fr.floor(), g0 = fg.floor(), b0 = fb.floor();
        if (r0 >= s) r0 = s - 1;
        if (g0 >= s) g0 = s - 1;
        if (b0 >= s) b0 = s - 1;
        final tr = fr - r0, tg = fg - g0, tb = fb - b0;
        final i0 = ((b0 * size + g0) * size + r0) * 3;
        final gain = useVig ? vig.gain((j.cropX + x + 0.5) / W, v) : 1.0;
        for (var c = 0; c < 3; c++) {
          final i = i0 + c;
          final c00 = lut[i] + (lut[i + dR] - lut[i]) * tr;
          final c10 = lut[i + dG] + (lut[i + dG + dR] - lut[i + dG]) * tr;
          final c01 = lut[i + dB] + (lut[i + dB + dR] - lut[i + dB]) * tr;
          final c11 =
              lut[i + dB + dG] +
              (lut[i + dB + dG + dR] - lut[i + dB + dG]) * tr;
          final c0 = c00 + (c10 - c00) * tg;
          final c1 = c01 + (c11 - c01) * tg;
          final val = (c0 + (c1 - c0) * tb) * gain;
          out[o + c] = _q(val);
        }
        out[o + 3] = 255;
        o += 4;
        si += 4;
      }
    }
  }

  static int _q(double v) {
    final i = (v * 255 + 0.5).floor();
    return i < 0 ? 0 : (i > 255 ? 255 : i);
  }

  // ------------------------------------------------------------- pass 2/3
  void _lowFrequencyEffects(Uint8List out, int w, int h, int longSide) {
    final f = math.max(2, (longSide / 320).round()); // block size
    final lw = (w + f - 1) ~/ f, lh = (h + f - 1) ~/ f;
    final n = lw * lh;
    final lumaLow = Float32List(n);
    final halo = Float32List(
      n * 3,
    ); // halation + bloom accumulation (pre-blur separate)
    final bloomSrc = Float32List(n);
    final halSrc = Float32List(n);
    final counts = Float32List(n);

    for (var y = 0; y < h; y += 2) {
      final ly = y ~/ f;
      for (var x = 0; x < w; x += 2) {
        final i = (y * w + x) * 4;
        final r = out[i] / 255.0,
            g = out[i + 1] / 255.0,
            b = out[i + 2] / 255.0;
        final l = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        final li = ly * lw + (x ~/ f);
        lumaLow[li] += l;
        counts[li] += 1;
        halSrc[li] += math.max(0.0, l - 0.72) * 3.5;
        bloomSrc[li] += math.max(0.0, l - 0.55) * 2.2;
      }
    }
    for (var i = 0; i < n; i++) {
      final c = counts[i] == 0 ? 1 : counts[i];
      lumaLow[i] /= c;
      halSrc[i] /= c;
      bloomSrc[i] /= c;
    }

    final longLow = math.max(lw, lh);
    // blur radii in low-res cells
    final halR = math.max(1, (longLow * 0.022).round());
    final bloomR = math.max(1, (longLow * 0.04).round());
    final clarR = math.max(2, (longLow * 0.08).round());
    final halB = j.halation > 0 ? _boxBlur(halSrc, lw, lh, halR, 3) : null;
    final bloomB = j.bloom > 0 ? _boxBlur(bloomSrc, lw, lh, bloomR, 3) : null;
    final clarB = j.clarity != 0 ? _boxBlur(lumaLow, lw, lh, clarR, 3) : null;

    final hk = j.halation / 100.0 * 0.9;
    final bk = j.bloom / 100.0 * 0.55;
    final ht = j.halationTint;
    for (var i = 0; i < n; i++) {
      final hv = halB == null ? 0.0 : halB[i] * hk;
      final bv = bloomB == null ? 0.0 : bloomB[i] * bk;
      halo[i * 3] = hv * ht[0] + bv * 1.0;
      halo[i * 3 + 1] = hv * ht[1] + bv * 0.95;
      halo[i * 3 + 2] = hv * ht[2] + bv * 0.88;
    }

    final cl = j.clarity / 100.0;
    final doClar = clarB != null;
    final inv = 1.0 / f;
    for (var y = 0; y < h; y++) {
      final gy = (y + 0.5) * inv - 0.5;
      var y0 = gy.floor();
      final ty = gy - y0;
      final y1 = (y0 + 1).clamp(0, lh - 1);
      y0 = y0.clamp(0, lh - 1);
      for (var x = 0; x < w; x++) {
        final gx = (x + 0.5) * inv - 0.5;
        var x0 = gx.floor();
        final tx = gx - x0;
        final x1 = (x0 + 1).clamp(0, lw - 1);
        x0 = x0.clamp(0, lw - 1);
        final w00 = (1 - tx) * (1 - ty),
            w10 = tx * (1 - ty),
            w01 = (1 - tx) * ty,
            w11 = tx * ty;
        final a = y0 * lw + x0,
            b = y0 * lw + x1,
            c = y1 * lw + x0,
            d = y1 * lw + x1;
        final i = (y * w + x) * 4;
        var r = out[i] / 255.0, g = out[i + 1] / 255.0, bl = out[i + 2] / 255.0;

        if (doClar) {
          final low =
              clarB[a] * w00 + clarB[b] * w10 + clarB[c] * w01 + clarB[d] * w11;
          final l = 0.2126 * r + 0.7152 * g + 0.0722 * bl;
          final mid = 4 * l * (1 - l);
          final delta = cl * 0.9 * (l - low) * (0.35 + 0.65 * mid);
          r += delta;
          g += delta;
          bl += delta;
        }
        final ar =
            halo[a * 3] * w00 +
            halo[b * 3] * w10 +
            halo[c * 3] * w01 +
            halo[d * 3] * w11;
        final ag =
            halo[a * 3 + 1] * w00 +
            halo[b * 3 + 1] * w10 +
            halo[c * 3 + 1] * w01 +
            halo[d * 3 + 1] * w11;
        final ab =
            halo[a * 3 + 2] * w00 +
            halo[b * 3 + 2] * w10 +
            halo[c * 3 + 2] * w01 +
            halo[d * 3 + 2] * w11;
        if (ar > 0 || ag > 0 || ab > 0) {
          // screen blend keeps highlights from clipping harshly
          r = 1 - (1 - _c(r)) * (1 - _c(ar));
          g = 1 - (1 - _c(g)) * (1 - _c(ag));
          bl = 1 - (1 - _c(bl)) * (1 - _c(ab));
        }
        out[i] = _q(r);
        out[i + 1] = _q(g);
        out[i + 2] = _q(bl);
      }
    }
  }

  static double _c(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

  /// Separable box blur on a single-channel float image, repeated [passes]
  /// times (≈ Gaussian), clamp-to-edge.
  static Float32List _boxBlur(
    Float32List src,
    int w,
    int h,
    int radius,
    int passes,
  ) {
    var a = Float32List.fromList(src);
    var b = Float32List(a.length);
    for (var p = 0; p < passes; p++) {
      _blurH(a, b, w, h, radius);
      _blurV(b, a, w, h, radius);
    }
    return a;
  }

  static void _blurH(Float32List s, Float32List d, int w, int h, int r) {
    final norm = 1.0 / (2 * r + 1);
    for (var y = 0; y < h; y++) {
      final row = y * w;
      var acc = 0.0;
      for (var k = -r; k <= r; k++) {
        acc += s[row + k.clamp(0, w - 1)];
      }
      for (var x = 0; x < w; x++) {
        d[row + x] = acc * norm;
        acc +=
            s[row + (x + r + 1).clamp(0, w - 1)] -
            s[row + (x - r).clamp(0, w - 1)];
      }
    }
  }

  static void _blurV(Float32List s, Float32List d, int w, int h, int r) {
    final norm = 1.0 / (2 * r + 1);
    for (var x = 0; x < w; x++) {
      var acc = 0.0;
      for (var k = -r; k <= r; k++) {
        acc += s[k.clamp(0, h - 1) * w + x];
      }
      for (var y = 0; y < h; y++) {
        d[y * w + x] = acc * norm;
        acc +=
            s[(y + r + 1).clamp(0, h - 1) * w + x] -
            s[(y - r).clamp(0, h - 1) * w + x];
      }
    }
  }

  // ------------------------------------------------------------- pass 4
  static const int tileSize = 512;

  void _sharpenAndGrain(Uint8List out, int w, int h, int longSide) {
    final sharp =
        j.sharpness / 100.0 * 1.4 * (j.qualityScale > 0.5 ? 1.0 : 0.0);
    final doSharp = sharp > 0;
    final shortSide = math.min(w, h);
    // grain scale relative to image resolution so a 12 MP and a 48 MP capture
    // show the same visual grain.
    final gsPx =
        (0.7 + 3.3 * j.grainSize / 100.0) * math.max(0.8, shortSide / 2200.0);
    final doGrain = j.grain > 0;
    final tile = doGrain ? makeGrainTile(gsPx, j.seed) : null;
    final sd = j.grain / 100.0 * 0.065;
    final cg = j.colourGrain ? 0.28 : 0.0;

    Uint8List? src;
    if (doSharp) src = Uint8List.fromList(out);

    for (var y = 0; y < h; y++) {
      final ym = y > 0 ? y - 1 : 0, yp = y < h - 1 ? y + 1 : h - 1;
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        var r = out[i] / 255.0, g = out[i + 1] / 255.0, b = out[i + 2] / 255.0;
        if (doSharp) {
          final xm = x > 0 ? x - 1 : 0, xp = x < w - 1 ? x + 1 : w - 1;
          double L(int xx, int yy) {
            final k = (yy * w + xx) * 4;
            return 0.2126 * src![k] + 0.7152 * src[k + 1] + 0.0722 * src[k + 2];
          }

          final blur =
              (L(xm, ym) +
                  2 * L(x, ym) +
                  L(xp, ym) +
                  2 * L(xm, y) +
                  4 * L(x, y) +
                  2 * L(xp, y) +
                  L(xm, yp) +
                  2 * L(x, yp) +
                  L(xp, yp)) /
              16.0;
          final detail = (L(x, y) - blur) / 255.0;
          final d = detail * sharp;
          r += d;
          g += d;
          b += d;
        }
        if (doGrain) {
          final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
          final l = lum < 0 ? 0.0 : (lum > 1 ? 1.0 : lum);
          // film-like response: strongest in midtones, fading in deep shadows and highlights
          final amp = sd * (0.25 + 0.75 * 4 * l * (1 - l)) * (1.0 - 0.3 * l);
          final tx = (x + _tileOff(x >> 9, y >> 9, 0)) & (tileSize - 1);
          final ty = (y + _tileOff(x >> 9, y >> 9, 1)) & (tileSize - 1);
          final t = (ty * tileSize + tx) * 4;
          final n = tile![t];
          r += amp * (n * (1 - cg) + tile[t + 1] * cg);
          g += amp * (n * (1 - cg) + tile[t + 2] * cg);
          b += amp * (n * (1 - cg) + tile[t + 3] * cg);
        }
        out[i] = _q(r);
        out[i + 1] = _q(g);
        out[i + 2] = _q(b);
      }
    }
  }

  int _tileOff(int bx, int by, int k) =>
      _hash(bx, by, j.seed + 17 * k + 3) % tileSize;

  static int _hash(int x, int y, int seed) {
    var h = (x * 374761393 + y * 668265263 + seed * 2246822519) & 0xFFFFFFFF;
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
    return (h ^ (h >> 16)) & 0xFFFFFFFF;
  }

  /// Unit-variance, wrap-around grain tile: 4 channels (luma, r, g, b).
  /// Public for tests.
  static Float32List makeGrainTile(double sizePx, int seed) {
    const n = tileSize;
    final rnd = math.Random(seed * 7919 + 13);
    final radius = math.max(0, (sizePx / 2).round());
    final out = Float32List(n * n * 4);
    for (var ch = 0; ch < 4; ch++) {
      var a = Float32List(n * n);
      for (var i = 0; i < a.length; i++) {
        // approx gaussian: sum of 4 uniforms
        a[i] =
            (rnd.nextDouble() +
            rnd.nextDouble() +
            rnd.nextDouble() +
            rnd.nextDouble() -
            2.0);
      }
      if (radius > 0) {
        final b = Float32List(n * n);
        for (var p = 0; p < 2; p++) {
          _wrapH(a, b, n, radius);
          _wrapV(b, a, n, radius);
        }
      }
      var mean = 0.0;
      for (final v in a) {
        mean += v;
      }
      mean /= a.length;
      var varr = 0.0;
      for (final v in a) {
        varr += (v - mean) * (v - mean);
      }
      final inv = 1.0 / math.sqrt(varr / a.length + 1e-12);
      for (var i = 0; i < a.length; i++) {
        out[i * 4 + ch] = (a[i] - mean) * inv;
      }
    }
    return out;
  }

  static void _wrapH(Float32List s, Float32List d, int n, int r) {
    final norm = 1.0 / (2 * r + 1);
    for (var y = 0; y < n; y++) {
      final row = y * n;
      for (var x = 0; x < n; x++) {
        var acc = 0.0;
        for (var k = -r; k <= r; k++) {
          acc += s[row + ((x + k) & (n - 1))];
        }
        d[row + x] = acc * norm;
      }
    }
  }

  static void _wrapV(Float32List s, Float32List d, int n, int r) {
    final norm = 1.0 / (2 * r + 1);
    for (var x = 0; x < n; x++) {
      for (var y = 0; y < n; y++) {
        var acc = 0.0;
        for (var k = -r; k <= r; k++) {
          acc += s[((y + k) & (n - 1)) * n + x];
        }
        d[y * n + x] = acc * norm;
      }
    }
  }
}
