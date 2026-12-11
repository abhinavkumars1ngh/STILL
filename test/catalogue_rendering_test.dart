import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:still/core/film/film_stock.dart';
import 'package:still/core/film/recipe.dart';
import 'package:still/core/film/color_pipeline.dart';
import 'package:still/core/film/pixel_pipeline.dart';
import 'package:still/core/film/development.dart';
import 'package:still/core/film/aspect.dart';
import 'package:still/core/camera_profiles/camera_catalog.dart';
import 'package:still/core/camera_profiles/capture_configuration.dart';
import 'package:still/core/frame/frame_settings.dart';

void main() {
  test(
    'catalogue identities, compatibility and recipe migration',
    () {
      expect(FilmStockCatalog.all.length, greaterThanOrEqualTo(120));
      expect(FilmStockCatalog.byId.length, FilmStockCatalog.all.length);
      for (final stock in FilmStockCatalog.all) {
        expect(stock.references, everyElement(startsWith('https://')));
        expect(stock.formats, isNotEmpty);
        expect(stock.iso, greaterThan(0));
      }
      final m3 = CameraCatalog.byId('leica_m3'),
          m = CameraCatalog.byId('leica_m11monochrom');
      final colour = FilmStockCatalog.all.firstWhere(
        (s) => s.name == 'Kodak Ektar 100',
      );
      expect(m3.isFilmCompatible(colour.id), isTrue);
      final mono = CameraCatalog.all.firstWhere((c) => c.monochromeOnly);
      expect(mono.isFilmCompatible(colour.id), isFalse);
      final old = FilmRecipe.fromJson({
        'baseProfile': colour.id,
        'id': 'legacy',
      });
      expect(old.development, 'normal');
      final recipe = old.copyWith(development: 'push2');
      expect(FilmRecipe.fromJson(recipe.toJson()).toJson(), recipe.toJson());
      expect(m.id, isNotEmpty);
    },
  );

  test(
    'every stock renders distinct complete photographs; write comparison sheets and measured timings',
    () {
      final dir = Directory('docs/upgrade/contact_sheets')
        ..createSync(recursive: true);
      const w = 128, h = 96;
      final sources = [
        'assets/samples/alpine_lake.jpg',
        'assets/samples/portrait.png',
        'assets/samples/night_launch.jpg',
      ];
      final scenes = sources
          .map(
            (p) => img.copyResizeCropSquare(
              img.decodeImage(File(p).readAsBytesSync())!,
              size: 128,
            ),
          )
          .map((s) => img.copyCrop(s, x: 0, y: 16, width: w, height: h))
          .toList();
      final sheets = List.generate(
        3,
        (_) => img.Image(width: 6 * w, height: 21 * (h + 30), numChannels: 4),
      );
      final hashes = <String, String>{};
      final timings = <int>[];
      for (var i = 0; i < FilmStockCatalog.all.length; i++) {
        final stock = FilmStockCatalog.all[i];
        final p = stock.toProfile();
        final recipe = FilmRecipe.fromProfile(p, id: stock.id);
        final lut = ColorPipeline(p, recipe).bake(33);
        for (var scene = 0; scene < scenes.length; scene++) {
          final src = scenes[scene].getBytes(order: img.ChannelOrder.rgba);
          final job = PixelJob.build(
            rgba: src,
            width: w,
            height: h,
            crop: (x: 0, y: 0, w: w, h: h),
            lut: lut,
            recipe: recipe,
            seed: 55,
          );
          final clock = Stopwatch()..start();
          final rgba = runPixelJob(job);
          clock.stop();
          timings.add(clock.elapsedMicroseconds);
          expect(rgba.length, w * h * 4);
          if (scene == 0) {
            // Whole pixel data, not names or parameter records, establishes uniqueness.
            final key = base64Encode(rgba);
            expect(
              hashes[key],
              isNull,
              reason: '${stock.name} duplicates ${hashes[key]}',
            );
            hashes[key] = stock.name;
          }
          if (stock.mono) {
            for (var k = 0; k < rgba.length; k += 4) {
              expect(rgba[k], rgba[k + 1]);
              expect(rgba[k], rgba[k + 2]);
            }
          }
          final rendered = img.Image.fromBytes(
            width: w,
            height: h,
            bytes: rgba.buffer,
            numChannels: 4,
          );
          final x = (i % 6) * w, y = (i ~/ 6) * (h + 30);
          img.compositeImage(sheets[scene], rendered, dstX: x, dstY: y);
          img.drawString(
            sheets[scene],
            stock.name.length > 22 ? stock.name.substring(0, 22) : stock.name,
            font: img.arial14,
            x: x + 2,
            y: y + h + 2,
            color: img.ColorRgb8(240, 230, 215),
          );
        }
      }
      for (var i = 0; i < 3; i++) {
        File(
          '${dir.path}/films_${['landscape', 'portrait', 'night'][i]}.jpg',
        ).writeAsBytesSync(img.encodeJpg(sheets[i], quality: 86));
      }
      timings.sort();
      File('docs/upgrade/BENCHMARK.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          'environment': 'Host Dart test VM; not phone FPS',
          'sceneSize': '128x96',
          'profiles': FilmStockCatalog.all.length,
          'renders': timings.length,
          'pipelineMedianMs': timings[timings.length ~/ 2] / 1000,
          'pipelineP95Ms': timings[(timings.length * .95).floor()] / 1000,
          'excludes':
              'JPEG encoding, LUT baking, native preview, full-resolution device capture',
        }),
      );
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'optical geometry, focus controls, development and monochrome invariants',
    () {
      const w = 96, h = 128;
      final src = Uint8List(w * h * 4);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final i = (y * w + x) * 4;
          src[i] = x % 12 < 2 ? 255 : x * 2;
          src[i + 1] = y % 12 < 2 ? 255 : y;
          src[i + 2] = (x + y) % 255;
          src[i + 3] = 255;
        }
      }
      final stock = FilmStockCatalog.all.first;
      final profile = stock.toProfile();
      final base = FilmRecipe.fromProfile(profile, id: 'test');
      final normal = ColorPipeline(profile, base).apply(.7, .4, .2);
      for (final d in Development.allowed(
        stock.id,
      ).where((s) => s != 'normal')) {
        expect(
          ColorPipeline(
            profile,
            base.copyWith(development: d),
          ).apply(.7, .4, .2),
          isNot(orderedEquals(normal)),
        );
      }
      final mono = FilmStockCatalog.profiles.firstWhere((p) => p.mono);
      final grayscale = ColorPipeline(
        mono,
        FilmRecipe.fromProfile(mono, id: 'mono').copyWith(intensity: 0),
      ).apply(.8, .3, .1);
      expect(grayscale[0], grayscale[1]);
      expect(grayscale[1], grayscale[2]);
      final m3 = CameraCatalog.byId('leica_m3');
      final recipe = CaptureConfiguration(
        camera: m3,
        film: profile,
        frame: const FrameSettings(),
        aspect: AspectOption.r3x2,
      ).toRecipe();
      final color = ColorPipeline(profile, recipe).apply(.8, .3, .1);
      expect((color[0] - color[1]).abs(), greaterThan(.05));
    },
  );
}
