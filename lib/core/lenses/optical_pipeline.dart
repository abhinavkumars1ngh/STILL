import 'dart:math' as math;
import 'dart:typed_data';
import 'optical_settings.dart';

/// Image-space interpretations, never claims to reconstruct missing scene/depth.
/// Coordinates and kernel radii are relative to the cropped output, so sample
/// previews and full resolution exports share geometry in either orientation.
class OpticalPipeline {
  static Uint8List apply(Uint8List src, int w, int h, OpticalSettings o) {
    if (o.strength <= 0) return src;
    final out = Uint8List(src.length), f = o.family, k = o.strength;
    final side = math.min(w, h).toDouble();
    double sample(double x, double y, int c) {
      x = x.clamp(0, w - 1.0);
      y = y.clamp(0, h - 1.0);
      final ix = x.floor(),
          iy = y.floor(),
          xx = math.min(ix + 1, w - 1),
          yy = math.min(iy + 1, h - 1);
      final dx = x - ix, dy = y - iy;
      return (src[(iy * w + ix) * 4 + c] * (1 - dx) +
                  src[(iy * w + xx) * 4 + c] * dx) *
              (1 - dy) +
          (src[(yy * w + ix) * 4 + c] * (1 - dx) +
                  src[(yy * w + xx) * 4 + c] * dx) *
              dy;
    }

    final ca = math.cos(o.angle), sa = math.sin(o.angle);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final nx = (x + .5) / w, ny = (y + .5) / h;
        final dx = (nx - o.focusX), dy = (ny - o.focusY);
        final rr = math.sqrt(dx * dx + dy * dy);
        final radial = math.sqrt(
          math.pow((nx - .5) * 2, 2) + math.pow((ny - .5) * 2, 2),
        );
        var sx = x.toDouble(),
            sy = y.toDouble(),
            blur = 0.0,
            mix = 0.0,
            gain = 1.0;
        if (f == 'circularFisheye' &&
            math.pow((x - w / 2) / (side / 2), 2) +
                    math.pow((y - h / 2) / (side / 2), 2) >
                1) {
          out[(y * w + x) * 4 + 3] = 255;
          continue;
        }
        if ([
          'circularFisheye',
          'fullFrameFisheye',
          'stereographic',
          'toy',
          'ultraWide',
        ].contains(f)) {
          final scale = f == 'stereographic'
              ? 1 / (1 + .4 * k * radial * radial)
              : 1 -
                    (f == 'toy'
                            ? .12
                            : f == 'ultraWide'
                            ? .06
                            : .32) *
                        k *
                        radial *
                        radial;
          sx = w / 2 + (x - w / 2) * scale;
          sy = h / 2 + (y - h / 2) * scale;
        }
        final edge = ((rr - o.focusRadius) / .35).clamp(0.0, 1.0);
        if ([
          'portrait',
          'selectiveFocus',
          'petzval',
          'helios',
          'mirror',
        ].contains(f)) {
          blur = side * .018 * k * edge;
          mix = edge * .85;
        }
        if (f == 'tiltShift') {
          final distance = (dx * sa + dy * ca).abs();
          mix = ((distance - o.focusRadius / 2) / .25).clamp(0.0, 1.0);
          blur = side * .025 * k * mix;
        }
        if ([
          'softFocus',
          'diffusion',
          'uncoated',
          'pinhole',
          'zonePlate',
        ].contains(f)) {
          blur = side * (f == 'pinhole' ? .006 : .012) * k;
          mix = f == 'pinhole' ? .9 : .45 * k;
        }
        if (f == 'toy') {
          blur = side * .007 * k * edge;
          mix = edge * .65;
        }
        if ([
          'pinhole',
          'toy',
          'petzval',
          'uncoated',
          'wide',
          'standard',
          'telephoto',
          'superTelephoto',
          'zoom',
        ].contains(f)) {
          gain =
              1 -
              (f == 'pinhole'
                      ? .65
                      : f == 'toy'
                      ? .4
                      : f == 'petzval'
                      ? .25
                      : .06) *
                  k *
                  math.min(1, radial * radial);
        }
        for (var c = 0; c < 3; c++) {
          var value = sample(sx, sy, c);
          if (blur > .05) {
            var sum = 0.0;
            for (var t = 0; t < 8; t++) {
              final a = t * math.pi / 4;
              var bx = sx + math.cos(a) * blur, by = sy + math.sin(a) * blur;
              if (f == 'petzval' || f == 'helios') {
                final theta =
                    (t - 3.5) * .02 * k * edge * (f == 'helios' ? 2 : 1);
                final px = sx - w * o.focusX, py = sy - h * o.focusY;
                bx = w * o.focusX + px * math.cos(theta) - py * math.sin(theta);
                by = h * o.focusY + px * math.sin(theta) + py * math.cos(theta);
              }
              if (f == 'zonePlate') {
                bx = sx + math.cos(a) * blur * (t.isEven ? 2 : .4);
                by = sy + math.sin(a) * blur * (t.isEven ? 2 : .4);
              }
              if (f != 'mirror' &&
                  f != 'zonePlate' &&
                  f != 'helios' &&
                  f != 'petzval') {
                final radius = t.isEven ? .45 : 1.0;
                bx = sx + (bx - sx) * radius;
                by = sy + (by - sy) * radius;
              }
              sum += sample(bx, by, c);
            }
            final avg = sum / 8;
            final amount = ['diffusion', 'softFocus'].contains(f)
                ? mix * (avg / 255)
                : mix;
            value = value * (1 - amount) + avg * amount;
          }
          if (f == 'anamorphic') {
            var streak = 0.0;
            for (var t = -3; t <= 3; t++) {
              streak += math.max(
                0,
                sample(sx + t * side * .018 * k, sy, c) - 180,
              );
            }
            value += streak / 7 * .55 * k;
          }
          if (f == 'prism') {
            final prism = sample((sx + w * .16 * (c - 1)) % w, sy, c);
            value = value * (1 - .35 * k) + prism * .35 * k;
          }
          if (f == 'toy') {
            value =
                value * (1 - .25 * k) +
                sample(sx + (c - 1) * side * .003 * k * radial, sy, c) *
                    .25 *
                    k;
          }
          if (f == 'uncoated') {
            value = value * (1 - .14 * k) + (c == 2 ? 18 : 25) * k;
          }
          if (f == 'macro') {
            final avg =
                (sample(sx - 1, sy, c) +
                    sample(sx + 1, sy, c) +
                    sample(sx, sy - 1, c) +
                    sample(sx, sy + 1, c)) /
                4;
            value += (value - avg) * .5 * k;
          }
          out[(y * w + x) * 4 + c] = (value * gain).round().clamp(0, 255);
        }
        out[(y * w + x) * 4 + 3] = 255;
      }
    }
    return out;
  }
}
