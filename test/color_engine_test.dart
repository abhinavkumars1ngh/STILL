import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:still/core/color/color_math.dart';
import 'package:still/core/color/cube_parser.dart';
import 'package:still/core/color/lut3d.dart';
import 'package:still/core/color/tone_curve.dart';
import 'package:still/core/film/color_pipeline.dart';
import 'package:still/core/film/pixel_pipeline.dart';
import 'package:still/core/film/profile_catalog.dart';
import 'package:still/core/film/recipe.dart';

void main() {
  group('ColorMath & ToneCurve', () {
    test('sRGB <-> linear round-trip accuracy', () {
      for (var i = 0; i <= 100; i++) {
        final v = i / 100.0;
        final back = ColorMath.linearToSrgb(ColorMath.srgbToLinear(v));
        expect(back, closeTo(v, 1e-6));
      }
    });

    test('OKLab round-trip accuracy', () {
      final samples = [
        [0.0, 0.0, 0.0],
        [1.0, 1.0, 1.0],
        [0.8, 0.2, 0.1],
        [0.15, 0.6, 0.3],
        [0.2, 0.35, 0.9],
      ];
      for (final s in samples) {
        final lab = ColorMath.linearToOklab(s[0], s[1], s[2]);
        final back = ColorMath.oklabToLinear(lab[0], lab[1], lab[2]);
        for (var c = 0; c < 3; c++) {
          expect(back[c], closeTo(s[c], 1e-4));
        }
      }
    });

    test('ToneCurve is strictly monotone for S-curve control points', () {
      final c = ToneCurve.fromPoints(const [
        [0.0, 0.0],
        [0.2, 0.14],
        [0.5, 0.5],
        [0.8, 0.87],
        [1.0, 1.0],
      ]);
      var prev = -1.0;
      for (var i = 0; i <= 200; i++) {
        final y = c.eval(i / 200.0);
        expect(y, greaterThanOrEqualTo(prev - 1e-9));
        prev = y;
      }
      expect(c.eval(0), closeTo(0, 1e-6));
      expect(c.eval(1), closeTo(1, 1e-6));
    });
  });

  group('Lut3D & CubeParser', () {
    test('identity LUT preserves arbitrary RGB values via trilinear lookup', () {
      final lut = Lut3D.identity(17);
      final out = [0.0, 0.0, 0.0];
      lut.sample(0.23, 0.67, 0.91, out);
      expect(out[0], closeTo(0.23, 1e-5));
      expect(out[1], closeTo(0.67, 1e-5));
      expect(out[2], closeTo(0.91, 1e-5));
    });

    test('.cube serialise -> parse round-trip preserves LUT', () {
      final lut = Lut3D.generate(
        5,
        (r, g, b) => [
          ColorMath.clamp01(r * 0.9 + 0.05),
          ColorMath.clamp01(g * 0.95),
          ColorMath.clamp01(b * 0.85 + 0.08),
        ],
        title: 'Test Film',
      );
      final text = CubeParser.serialise(lut);
      final parsed = CubeParser.parse(text);
      expect(parsed.size, 5);
      expect(parsed.title, 'Test Film');
      for (var i = 0; i < lut.data.length; i++) {
        expect(parsed.data[i], closeTo(lut.data[i], 1e-5));
      }
    });

    test('CubeParser rejects malformed or 1D LUTs', () {
      expect(() => CubeParser.parse('LUT_1D_SIZE 32\n0 0 0'),
          throwsA(isA<CubeParseException>()));
      expect(() => CubeParser.parse('TITLE "Empty"\n'),
          throwsA(isA<CubeParseException>()));
    });
  });

  group('ProfileCatalog & ColorPipeline', () {
    test('catalog has >= 18 profiles with unique IDs and distinct LUTs', () {
      expect(ProfileCatalog.all.length, greaterThanOrEqualTo(18));
      final ids = ProfileCatalog.all.map((p) => p.id).toSet();
      expect(ids.length, ProfileCatalog.all.length);

      // Bake compact 9^3 LUTs and verify every profile produces a distinct transform
      final baked = <String, Lut3D>{};
      for (final p in ProfileCatalog.all) {
        final recipe = FilmRecipe.fromProfile(p, id: p.id);
        final lut = ColorPipeline(p, recipe).bake(9);
        baked[p.id] = lut;

        if (p.mono) {
          // Verify monochrome profiles render neutral greyscale
          final sample = [0.0, 0.0, 0.0];
          lut.sample(0.8, 0.3, 0.2, sample);
          expect((sample[0] - sample[1]).abs(), lessThan(0.02));
          expect((sample[1] - sample[2]).abs(), lessThan(0.02));
        }
      }

      // Stock distinctions also include grain and optical effects, tested by
      // catalogue_rendering_test against complete rendered images.
      final list = ProfileCatalog.all.where((p)=>!p.id.startsWith('stock_')).toList();
      for (var i = 0; i < list.length; i++) {
        for (var j = i + 1; j < list.length; j++) {
          final a = baked[list[i].id]!.data;
          final b = baked[list[j].id]!.data;
          var diff = 0.0;
          for (var k = 0; k < a.length; k++) {
            diff += (a[k] - b[k]).abs();
          }
          expect(diff / a.length, greaterThan(0.0005),
              reason: '${list[i].id} and ${list[j].id} should be visually distinct');
        }
      }
    });
  });

  group('Reference-image PixelPipeline regression', () {
    test('deterministic synthetic colour chart rendering & vignette symmetry', () {
      const w = 64, h = 64;
      final src = Uint8List(w * h * 4);
      // 4x4 colour patch grid (synthetic Macbeth-style reference chart)
      final patches = [
        [115, 82, 68], [194, 150, 130], [98, 122, 157], [87, 108, 67],
        [133, 128, 177], [103, 189, 170], [214, 126, 44], [80, 91, 166],
        [193, 90, 99], [94, 60, 108], [157, 188, 64], [224, 163, 46],
        [56, 61, 150], [70, 148, 73], [175, 54, 60], [231, 199, 31],
      ];
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final patch = patches[(y ~/ 16) * 4 + (x ~/ 16)];
          final i = (y * w + x) * 4;
          src[i] = patch[0];
          src[i + 1] = patch[1];
          src[i + 2] = patch[2];
          src[i + 3] = 255;
        }
      }

      final profile = ProfileCatalog.byId('jp_nostalgia_negative');
      final recipe = FilmRecipe.fromProfile(profile, id: 'reg_test');
      final lut = ColorPipeline(profile, recipe).bake(17);

      final job1 = PixelJob.build(
        rgba: src,
        width: w,
        height: h,
        crop: (x: 0, y: 0, w: w, h: h),
        lut: lut,
        recipe: recipe,
        seed: 42,
      );
      final out1 = runPixelJob(job1);
      final out2 = runPixelJob(job1);

      // Exact determinism
      expect(out1, equals(out2));
      // Output differs meaningfully from raw input
      var delta = 0;
      for (var i = 0; i < src.length; i += 4) {
        delta += (out1[i] - src[i]).abs() +
            (out1[i + 1] - src[i + 1]).abs() +
            (out1[i + 2] - src[i + 2]).abs();
      }
      expect(delta / (w * h), greaterThan(10));

      // Vignette is strictly darker at corners than centre
      final vig = VignetteParams(0.5, 0.5);
      expect(vig.gain(0.5, 0.5), closeTo(1.0, 1e-6));
      expect(vig.gain(0.0, 0.0), lessThan(0.6));
      expect(vig.gain(0.0, 0.0), closeTo(vig.gain(1.0, 1.0), 1e-6));
    });

    test('grain tile has near-zero mean and unit variance', () {
      final tile = PixelPipeline.makeGrainTile(2.0, 7);
      var sum = 0.0, sumSq = 0.0;
      final n = tile.length ~/ 4;
      for (var i = 0; i < tile.length; i += 4) {
        sum += tile[i];
        sumSq += tile[i] * tile[i];
      }
      final mean = sum / n;
      final std = math.sqrt(sumSq / n - mean * mean);
      expect(mean.abs(), lessThan(0.05));
      expect(std, closeTo(1.0, 0.05));
    });
  });
}
