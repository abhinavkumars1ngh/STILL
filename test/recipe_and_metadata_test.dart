import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:still/core/camera/frame_analysis.dart';
import 'package:still/core/film/aspect.dart';
import 'package:still/core/film/profile_catalog.dart';
import 'package:still/core/film/recipe.dart';
import 'package:still/core/frame/date_stamp_formatter.dart';
import 'package:still/core/frame/frame_renderer.dart';
import 'package:still/core/frame/frame_settings.dart';
import 'package:still/core/metadata/capture_metadata.dart';

void main() {
  group('FilmRecipe JSON schema', () {
    test('export & import round-trips all fields including frame settings', () {
      final orig = FilmRecipe.fromProfile(
        ProfileCatalog.byId('an_tungsten_800'),
        id: 'c1',
        name: 'Night Neon 800',
        aspect: AspectOption.r65x24,
        frame: const FrameSettings(
          style: FrameStyle.nordicSignature,
          signature: 'ABHINAV',
          borderScale: 1.2,
          stamp: DateStampSettings(
            enabled: true,
            format: StampFormat.mdy,
            withTime: true,
            corner: StampCorner.bottomLeft,
          ),
        ),
      ).copyWith(
        intensity: 0.85,
        highlightTone: 0.3,
        shadowTone: -0.2,
        wbShiftAB: 3,
        wbShiftGM: -2,
        halation: 75,
        grain: 42,
      );

      final exported = FilmRecipe.exportJson([orig]);
      final imported = FilmRecipe.importJson(exported);
      expect(imported.length, 1);
      final r = imported.first;
      expect(r.name, 'Night Neon 800');
      expect(r.baseProfileId, 'an_tungsten_800');
      expect(r.aspect, AspectOption.r65x24);
      expect(r.intensity, closeTo(0.85, 1e-6));
      expect(r.wbShiftAB, 3);
      expect(r.wbShiftGM, -2);
      expect(r.halation, 75);
      expect(r.frame.style, FrameStyle.nordicSignature);
      expect(r.frame.signature, 'ABHINAV');
      expect(r.frame.stamp.enabled, true);
      expect(r.frame.stamp.format, StampFormat.mdy);
      expect(r.frame.stamp.corner, StampCorner.bottomLeft);
    });

    test('rejects invalid JSON or newer schema versions', () {
      expect(() => FilmRecipe.importJson('not json'), throwsFormatException);
      expect(
        () => FilmRecipe.importJson(
            '{"format":"still.recipe","schema":99,"recipes":[]}'),
        throwsFormatException,
      );
    });
  });

  group('Metadata & DateStamp formatting', () {
    test('formats exposure line honestly without inventing missing fields', () {
      final full = CaptureMetadata(
        focalLength35mm: 28,
        aperture: 1.8,
        iso: 100,
        exposureSeconds: 1 / 250,
        dateTime: DateTime(2026, 12, 10, 14, 30),
      );
      expect(MetaFormat.longDate(full.dateTime), '10 DEC 2026');
      expect(MetaFormat.exposureLine(full), '28mm · f/1.8 · ISO 100 · 1/250s');

      final partial = CaptureMetadata(
        iso: 400,
        exposureSeconds: 2.0,
        dateTime: DateTime(2026, 12, 10),
      );
      expect(MetaFormat.exposureLine(partial), 'ISO 400 · 2s');
    });

    test('formats quartz date stamps across all styles', () {
      final dt = DateTime(2026, 12, 10, 9, 5);
      expect(
        DateStampFormatter.format(
            dt, const DateStampSettings(format: StampFormat.ymd2, twoDigitYear: true)),
        "'26 12 10",
      );
      expect(
        DateStampFormatter.format(
            dt, const DateStampSettings(format: StampFormat.mdy, twoDigitYear: true)),
        "DEC 10 '26",
      );
      expect(
        DateStampFormatter.format(
            dt, const DateStampSettings(format: StampFormat.dmy, twoDigitYear: false)),
        '10.12.2026',
      );
      expect(
        DateStampFormatter.format(
            dt, const DateStampSettings(format: StampFormat.ymd2, withTime: true)),
        "'26 12 10  09:05",
      );
    });
  });

  group('Aspect ratios & FrameLayout placement', () {
    test('all 7 aspect ratios crop without upscaling and respect orientation', () {
      for (final a in AspectOption.values) {
        final land = a.cropRect(4032, 3024);
        expect(land.w, lessThanOrEqualTo(4032));
        expect(land.h, lessThanOrEqualTo(3024));
        expect(land.w / land.h, closeTo(a.ratio, 0.01));

        final port = a.cropRect(3024, 4032);
        expect(port.w, lessThanOrEqualTo(3024));
        expect(port.h, lessThanOrEqualTo(4032));
        expect(port.h / port.w, closeTo(a.ratio, 0.01));
      }
    });

    test('all 6 frame styles add borders outside the photograph (never crop)', () {
      const pw = 3000, ph = 4000;
      for (final st in FrameStyle.values) {
        final layout = FrameLayout.compute(
          photoWidth: pw,
          photoHeight: ph,
          settings: FrameSettings(style: st),
        );
        expect(layout.photoRect.width, pw.toDouble());
        expect(layout.photoRect.height, ph.toDouble());
        expect(layout.outputWidth, greaterThanOrEqualTo(pw));
        expect(layout.outputHeight, greaterThanOrEqualTo(ph));

        if (st == FrameStyle.clean || st == FrameStyle.analogueDateBack) {
          expect(layout.outputWidth, pw);
          expect(layout.outputHeight, ph);
        } else {
          expect(layout.outputWidth, greaterThan(pw));
          expect(layout.outputHeight, greaterThan(ph));
          expect(layout.bottomBorder, greaterThan(layout.topBorder));
        }
      }
    });
  });

  group('FrameAnalyzer (histogram, zebra, peaking)', () {
    test('detects clipped highlights and sharp edges', () {
      const w = 16, h = 16;
      final luma = Uint8List(w * h);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          luma[y * w + x] = x < 8 ? 20 : 250; // hard vertical edge + clipped right half
        }
      }
      final res = FrameAnalyzer.analyze(
        luma: luma,
        width: w,
        height: h,
        computeZebra: true,
        computePeaking: true,
      );
      expect(res.clippedHighlights, closeTo(0.5, 0.01));
      expect(res.zebraMask!.where((v) => v > 0).length, 128);
      expect(res.peakingMask!.where((v) => v > 0).length, greaterThan(10));
    });
  });
}
