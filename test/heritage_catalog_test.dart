import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:still/core/camera_profiles/camera_catalog.dart';
import 'package:still/core/camera_profiles/camera_manufacturer.dart';
import 'package:still/core/camera_profiles/capture_configuration.dart';
import 'package:still/core/camera_profiles/frame_preset.dart';
import 'package:still/core/camera_profiles/iconic_kits.dart';
import 'package:still/core/film/aspect.dart';
import 'package:still/core/film/color_pipeline.dart';
import 'package:still/core/film/pixel_pipeline.dart';
import 'package:still/core/film/profile_catalog.dart';

void main() {
  group('Photographic Heritage Expansion (v1.3.0)', () {
    test('contains >= 180 unique verified cameras across all 16 manufacturers', () {
      expect(CameraCatalog.all.length, greaterThanOrEqualTo(180));
      final ids = CameraCatalog.all.map((c) => c.id).toSet();
      expect(ids.length, CameraCatalog.all.length);

      for (final m in CameraManufacturer.values) {
        expect(
          CameraCatalog.forManufacturer(m),
          isNotEmpty,
          reason: '${m.displayName} must have at least one camera body',
        );
      }

      for (final col in CameraCatalog.collections) {
        expect(
          CameraCatalog.inCollection(col),
          isNotEmpty,
          reason: 'Collection "$col" must not be empty',
        );
      }

      for (final cam in CameraCatalog.all) {
        expect(cam.introYear, inInclusiveRange(1900, 2026));
        expect(cam.mountSystem, isNotEmpty);
        expect(cam.recommendedLenses, isNotEmpty);
        expect(cam.collections, isNotEmpty);
        expect(cam.sourceReference, startsWith('https://'));
      }
    });

    test('Hasselblad 205FCC priority record & 3 kits are complete and accurate', () {
      final h205 = CameraCatalog.byId('hassy_205fcc');
      expect(h205.modelName, 'Hasselblad 205FCC');
      expect(h205.introYear, 1995);
      expect(h205.recommendedAspect, AspectOption.r1x1);
      expect(h205.supportedAspects, containsAll([AspectOption.r1x1, AspectOption.r6x45]));
      expect(h205.filmFormats, contains('120'));
      expect(h205.recommendedLenses.join(' '), contains('110mm f/2'));
      expect(h205.recommendedLenses.join(' '), contains('Distagon'));
      expect(h205.recommendedLenses.join(' '), contains('Planar'));
      expect(h205.recommendedLenses.join(' '), contains('Sonnar'));
      expect(h205.historicalNotes, contains('Zone'));
      expect(h205.isFilmCompatible('an_portrait_400'), isTrue);
      expect(h205.isFilmCompatible('an_vivid_100'), isTrue);
      expect(h205.isFilmCompatible('an_mono_400'), isTrue);

      final h205Kits = IconicKitCatalog.all
          .where((k) => k.cameraId == 'hassy_205fcc')
          .toList();
      expect(h205Kits.length, greaterThanOrEqualTo(3));
    });

    test('all Iconic Kits resolve to valid cameras, compatible films, aspects & frames', () {
      expect(IconicKitCatalog.all.length, greaterThanOrEqualTo(17));
      for (final kit in IconicKitCatalog.all) {
        expect(CameraCatalog.containsId(kit.cameraId), isTrue, reason: kit.id);
        final cam = kit.camera;
        expect(ProfileCatalog.exists(kit.filmId), isTrue, reason: kit.id);
        expect(
          cam.isFilmCompatible(kit.filmId),
          isTrue,
          reason: '${kit.title}: ${kit.filmId} must be compatible with ${cam.modelName}',
        );
        expect(
          FramePreset.byId(kit.framePresetId).id,
          kit.framePresetId,
          reason: '${kit.title} frame preset must exist',
        );
      }
    });

    test('dedicated monochrome bodies strictly enforce monochrome output', () {
      final monoBodies =
          CameraCatalog.all.where((c) => c.monochromeOnly).toList();
      expect(
        monoBodies.map((c) => c.id),
        containsAll(['leica_m11_mono', 'leica_m10_mono', 'leica_q2_mono']),
      );
      for (final body in monoBodies) {
        for (final f in body.compatibleFilms) {
          expect(f.mono, isTrue, reason: '${body.modelName} -> ${f.name}');
        }
      }
    });

    test('authentic formats & camera-specific aspect recommendations are verified', () {
      expect(CameraCatalog.byId('hassy_205fcc').recommendedAspect, AspectOption.r1x1);
      expect(CameraCatalog.byId('mamiya_rz67_proii').recommendedAspect, AspectOption.r6x7);
      expect(CameraCatalog.byId('fuji_gw690iii').recommendedAspect, AspectOption.r6x9);
      expect(CameraCatalog.byId('hassy_xpan').recommendedAspect, AspectOption.r65x24);
      expect(CameraCatalog.byId('rollei_28f').recommendedAspect, AspectOption.r1x1);
      expect(CameraCatalog.byId('olympus_pen_ft').recommendedAspect, AspectOption.rHalfFrame);
      expect(CameraCatalog.byId('pentax_17').recommendedAspect, AspectOption.rHalfFrame);
      expect(CameraCatalog.byId('polaroid_sx70').recommendedAspect, AspectOption.rInstantSquare);
      expect(CameraCatalog.byId('lf_linhof_technika').recommendedAspect, AspectOption.r4x5);
    });

    test('renders representative heritage cameras on identical source & writes contact sheet', () {
      final srcFile = File('assets/samples/alpine_lake.jpg');
      expect(srcFile.existsSync(), isTrue);
      final decoded = img.decodeImage(srcFile.readAsBytesSync())!;
      final base = img.copyResize(decoded, width: 240);

      final featured = [
        ('hassy_205fcc', 'an_portrait_400'),
        ('mamiya_rz67_proii', 'an_portrait_160'),
        ('contax_645', 'an_portrait_400'),
        ('leica_m6', 'an_trix_400'),
        ('leica_m11_mono', 'de_monochrome_detail'),
        ('fuji_x100vi', 'jp_nostalgia_negative'),
        ('fuji_gw690iii', 'stock_fujifilm_velvia_50'),
        ('hassy_xpan', 'an_tungsten_800'),
        ('pentax_67', 'an_portrait_400'),
        ('rollei_28f', 'an_mono_400'),
        ('contax_t2', 'an_golden_200'),
        ('polaroid_sx70', 'an_golden_200'),
      ];

      const cols = 4;
      const rows = 3;
      const pad = 8;
      final tw = base.width;
      final th = base.height;
      final sheet = img.Image(
        width: cols * tw + (cols + 1) * pad,
        height: rows * th + (rows + 1) * pad,
      );
      img.fill(sheet, color: img.ColorRgb8(14, 14, 13));

      for (var i = 0; i < featured.length; i++) {
        final (camId, filmId) = featured[i];
        final cam = CameraCatalog.byId(camId);
        final film = ProfileCatalog.byId(filmId);
        final recipe = CaptureConfiguration(
          camera: cam,
          film: film,
          frame: FramePreset.recommendedFor(cam),
          aspect: AspectOption.r3x2,
        ).toRecipe();

        final lut = ColorPipeline(recipe.profile, recipe).bake(17);
        final srcBytes = base.getBytes(order: img.ChannelOrder.rgba);
        final job = PixelJob.build(
          rgba: srcBytes,
          width: tw,
          height: th,
          crop: (x: 0, y: 0, w: tw, h: th),
          lut: lut,
          recipe: recipe,
          seed: 42 + i,
        );
        final outBytes = runPixelJob(job);
        expect(outBytes.length, tw * th * 4);
        final out = img.Image.fromBytes(
          width: tw,
          height: th,
          bytes: outBytes.buffer,
          numChannels: 4,
          order: img.ChannelOrder.rgba,
        );

        // Verify monochrome cameras actually render monochrome pixels (R == G == B)
        if (cam.monochromeOnly || film.mono) {
          final px = out.getPixel(tw ~/ 2, th ~/ 2);
          expect((px.r - px.g).abs(), lessThanOrEqualTo(4));
          expect((px.g - px.b).abs(), lessThanOrEqualTo(4));
        }

        final cx = pad + (i % cols) * (tw + pad);
        final cy = pad + (i ~/ cols) * (th + pad);
        img.compositeImage(sheet, out, dstX: cx, dstY: cy);
      }

      final outDir = Directory('docs/heritage');
      if (!outDir.existsSync()) outDir.createSync(recursive: true);
      final outFile = File('docs/heritage/contact_sheet_heritage.jpg');
      outFile.writeAsBytesSync(img.encodeJpg(sheet, quality: 88));
      expect(outFile.existsSync(), isTrue);
      expect(outFile.lengthSync(), greaterThan(10000));
    });
  });
}
