import 'dart:typed_data';

import 'color_math.dart';

/// A cubic 3D LUT, `size`³ entries, R fastest, then G, then B — the same
/// ordering as the Adobe/Resolve `.cube` format and the native GPU preview.
/// Values are display-referred sRGB in [0,1] (float32).
class Lut3D {
  final int size;
  final Float32List data; // size^3 * 3
  final String title;

  Lut3D(this.size, this.data, {this.title = ''}) {
    if (data.length != size * size * size * 3) {
      throw ArgumentError('LUT data length ${data.length} != ${size * size * size * 3}');
    }
  }

  factory Lut3D.identity(int size) {
    final d = Float32List(size * size * size * 3);
    var i = 0;
    for (var b = 0; b < size; b++) {
      for (var g = 0; g < size; g++) {
        for (var r = 0; r < size; r++) {
          d[i++] = r / (size - 1);
          d[i++] = g / (size - 1);
          d[i++] = b / (size - 1);
        }
      }
    }
    return Lut3D(size, d, title: 'identity');
  }

  /// Builds a LUT by evaluating [fn] (input rgb in [0,1] -> output rgb) at
  /// every lattice node.
  factory Lut3D.generate(int size, List<double> Function(double r, double g, double b) fn,
      {String title = ''}) {
    final d = Float32List(size * size * size * 3);
    var i = 0;
    final s = size - 1;
    for (var b = 0; b < size; b++) {
      for (var g = 0; g < size; g++) {
        for (var r = 0; r < size; r++) {
          final o = fn(r / s, g / s, b / s);
          d[i++] = o[0];
          d[i++] = o[1];
          d[i++] = o[2];
        }
      }
    }
    return Lut3D(size, d, title: title);
  }

  /// Trilinear lookup — mirrors the GPU sampler (hardware trilinear on node
  /// centres), so CPU full-res and GPU preview agree to within 8-bit rounding.
  void sample(double r, double g, double b, List<double> out) {
    final s = size - 1;
    final fr = ColorMath.clamp01(r) * s;
    final fg = ColorMath.clamp01(g) * s;
    final fb = ColorMath.clamp01(b) * s;
    var r0 = fr.floor(), g0 = fg.floor(), b0 = fb.floor();
    if (r0 >= s) r0 = s - 1;
    if (g0 >= s) g0 = s - 1;
    if (b0 >= s) b0 = s - 1;
    final tr = fr - r0, tg = fg - g0, tb = fb - b0;
    final i000 = ((b0 * size + g0) * size + r0) * 3;
    final dR = 3, dG = size * 3, dB = size * size * 3;
    for (var c = 0; c < 3; c++) {
      final c000 = data[i000 + c];
      final c100 = data[i000 + dR + c];
      final c010 = data[i000 + dG + c];
      final c110 = data[i000 + dG + dR + c];
      final c001 = data[i000 + dB + c];
      final c101 = data[i000 + dB + dR + c];
      final c011 = data[i000 + dB + dG + c];
      final c111 = data[i000 + dB + dG + dR + c];
      final c00 = c000 + (c100 - c000) * tr;
      final c10 = c010 + (c110 - c010) * tr;
      final c01 = c001 + (c101 - c001) * tr;
      final c11 = c011 + (c111 - c011) * tr;
      final c0 = c00 + (c10 - c00) * tg;
      final c1 = c01 + (c11 - c01) * tg;
      out[c] = c0 + (c1 - c0) * tb;
    }
  }

  /// RGBA8 payload for the native preview (`setLut`).
  Uint8List toRgba8() {
    final n = size * size * size;
    final out = Uint8List(n * 4);
    for (var i = 0; i < n; i++) {
      out[i * 4] = (ColorMath.clamp01(data[i * 3]) * 255 + 0.5).floor();
      out[i * 4 + 1] = (ColorMath.clamp01(data[i * 3 + 1]) * 255 + 0.5).floor();
      out[i * 4 + 2] = (ColorMath.clamp01(data[i * 3 + 2]) * 255 + 0.5).floor();
      out[i * 4 + 3] = 255;
    }
    return out;
  }

  /// Resamples this LUT to [newSize] (used to normalise imported LUTs of
  /// arbitrary size to the engine's 33-point lattice).
  Lut3D resample(int newSize) {
    if (newSize == size) return this;
    final tmp = [0.0, 0.0, 0.0];
    return Lut3D.generate(newSize, (r, g, b) {
      sample(r, g, b, tmp);
      return [tmp[0], tmp[1], tmp[2]];
    }, title: title);
  }

  /// Composes `this` followed by [next]: out = next(this(x)).
  Lut3D then(Lut3D next, {int? outSize}) {
    final s = outSize ?? size;
    final t1 = [0.0, 0.0, 0.0], t2 = [0.0, 0.0, 0.0];
    return Lut3D.generate(s, (r, g, b) {
      sample(r, g, b, t1);
      next.sample(t1[0], t1[1], t1[2], t2);
      return [t2[0], t2[1], t2[2]];
    }, title: title);
  }

  /// Linear blend between [this] and [other] by [t].
  Lut3D mix(Lut3D other, double t) {
    final o = other.size == size ? other : other.resample(size);
    final d = Float32List(data.length);
    for (var i = 0; i < d.length; i++) {
      d[i] = data[i] + (o.data[i] - data[i]) * t;
    }
    return Lut3D(size, d, title: title);
  }
}
