import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:still/core/camera/viewfinder_geometry.dart';
import 'package:still/core/color/lut3d.dart';
import 'package:still/core/film/aspect.dart';
import 'package:still/core/film/pixel_pipeline.dart';
import 'package:still/core/film/profile_catalog.dart';
import 'package:still/core/film/recipe.dart';
import 'package:still/core/frame/frame_renderer.dart';
import 'package:still/core/frame/frame_settings.dart';

void main() {
  group('WYSIWYG Viewfinder-to-Capture Composition Accuracy', () {
    test('sensorRect never crops or stretches across iPhone SE and Galaxy S21 containers', () {
      final containers = [
        const Size(347, 360), // iPhone SE 2020 standard viewfinder slot
        const Size(347, 510), // iPhone SE 2020 Full Viewfinder slot
        const Size(384, 520), // Galaxy S21 standard viewfinder slot
        const Size(384, 680), // Galaxy S21 Full Viewfinder slot
      ];
      for (final box in containers) {
        for (final aspect in AspectOption.values) {
          final g = ViewfinderGeometry.compute(
            containerSize: box,
            sensorWidth: 720,
            sensorHeight: 960,
            aspect: aspect,
          );
          expect(g.sensorRect.width, lessThanOrEqualTo(box.width + 0.01));
          expect(g.sensorRect.height, lessThanOrEqualTo(box.height + 0.01));
          // Exact 3:4 sensor aspect preserved (zero stretching)
          expect(g.sensorRect.width / g.sensorRect.height, closeTo(0.75, 1e-4));
          // Crop rect strictly contained inside sensorRect
          expect(g.cropRect.left, greaterThanOrEqualTo(g.sensorRect.left - 0.01));
          expect(g.cropRect.top, greaterThanOrEqualTo(g.sensorRect.top - 0.01));
          expect(g.cropRect.right, lessThanOrEqualTo(g.sensorRect.right + 0.01));
          expect(g.cropRect.bottom, lessThanOrEqualTo(g.sensorRect.bottom + 0.01));
        }
      }
    });

    test('preview normalized crop matches full-res PixelPipeline export for all 7 aspect ratios', () {
      // Synthetic 120×160 reference grid where each pixel encodes its (x, y)
      // coordinate in R and G channels so any unexpected crop/shift is caught.
      const srcW = 120, srcH = 160;
      final src = Uint8List(srcW * srcH * 4);
      for (var y = 0; y < srcH; y++) {
        for (var x = 0; x < srcW; x++) {
          final i = (y * srcW + x) * 4;
          src[i] = ((x / (srcW - 1)) * 255).round();
          src[i + 1] = ((y / (srcH - 1)) * 255).round();
          src[i + 2] = 128;
          src[i + 3] = 255;
        }
      }

      final identity = Lut3D.identity(17);
      final cleanRecipe = FilmRecipe.fromProfile(
        ProfileCatalog.byId('nd_natural'),
        id: 'accuracy_test',
      ).copyWith(grain: 0, vignette: 0, sharpness: 0, clarity: 0, halation: 0, bloom: 0);

      for (final aspect in AspectOption.values) {
        // 1. Live viewfinder geometry on preview resolution (720×960)
        final g = ViewfinderGeometry.compute(
          containerSize: const Size(347, 420),
          sensorWidth: 720,
          sensorHeight: 960,
          aspect: aspect,
        );

        // 2. Full-resolution export crop on 3024×4032 (4:3 portrait sensor)
        final fullCrop = aspect.cropRect(3024, 4032);
        expect(g.normalizedCrop.left, closeTo(fullCrop.x / 3024, 0.002));
        expect(g.normalizedCrop.top, closeTo(fullCrop.y / 4032, 0.002));
        expect(g.normalizedCrop.width, closeTo(fullCrop.w / 3024, 0.002));
        expect(g.normalizedCrop.height, closeTo(fullCrop.h / 4032, 0.002));

        // 3. Run synthetic reference grid through PixelPipeline and verify
        // top-left and bottom-right exported pixels match normalizedCrop bounds
        final gridCrop = aspect.cropRect(srcW, srcH);
        final out = runPixelJob(
          PixelJob.build(
            rgba: src,
            width: srcW,
            height: srcH,
            crop: gridCrop,
            lut: identity,
            recipe: cleanRecipe,
            seed: 1,
          ),
        );
        final expectedMinR = (g.normalizedCrop.left * 255).round();
        final expectedMinG = (g.normalizedCrop.top * 255).round();
        final expectedMaxR = ((g.normalizedCrop.right - 1 / srcW) * 255).round();
        final expectedMaxG = ((g.normalizedCrop.bottom - 1 / srcH) * 255).round();

        // Top-left pixel of exported image
        expect(out[0], closeTo(expectedMinR, 4));
        expect(out[1], closeTo(expectedMinG, 4));

        // Bottom-right pixel of exported image
        final last = (gridCrop.w * gridCrop.h - 1) * 4;
        expect(out[last], closeTo(expectedMaxR, 4));
        expect(out[last + 1], closeTo(expectedMaxG, 4));

        // 4. Adding a decorative frame must NEVER crop the exported photo
        final framed = FrameLayout.compute(
          photoWidth: fullCrop.w,
          photoHeight: fullCrop.h,
          settings: const FrameSettings(style: FrameStyle.nordicSignature),
        );
        expect(framed.photoRect.width, fullCrop.w.toDouble());
        expect(framed.photoRect.height, fullCrop.h.toDouble());
      }
    });

    test('tap-to-focus coordinate round-trip is exact even with letterboxing', () {
      final g = ViewfinderGeometry.compute(
        containerSize: const Size(380, 380), // square container around 3:4 sensor
        sensorWidth: 720,
        sensorHeight: 960,
        aspect: AspectOption.r3x2,
      );
      // Taps outside sensorRect return null
      expect(g.containerPointToSensorNormalized(const Offset(5, 190)), isNull);
      // Taps inside sensorRect round-trip accurately
      final tap = Offset(g.sensorRect.left + g.sensorRect.width * 0.35,
          g.sensorRect.top + g.sensorRect.height * 0.62);
      final norm = g.containerPointToSensorNormalized(tap)!;
      expect(norm.dx, closeTo(0.35, 1e-5));
      expect(norm.dy, closeTo(0.62, 1e-5));
      final back = g.sensorNormalizedToContainer(norm);
      expect(back.dx, closeTo(tap.dx, 1e-4));
      expect(back.dy, closeTo(tap.dy, 1e-4));
    });
  });
}
