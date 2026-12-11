import 'package:flutter_test/flutter_test.dart';
import 'package:still/core/camera_profiles/camera_catalog.dart';
import 'package:still/core/camera_profiles/camera_manufacturer.dart';
import 'package:still/core/camera_profiles/capture_configuration.dart';
import 'package:still/core/camera_profiles/frame_preset.dart';
import 'package:still/core/film/aspect.dart';
import 'package:still/core/film/profile_catalog.dart';
import 'package:still/core/storage/settings_store.dart';

void main() {
  group('CameraCatalog (191 heritage models across 16 manufacturers)', () {
    test('contains expanded Fujifilm, Leica, Hasselblad and heritage models with unique IDs', () {
      expect(CameraCatalog.forManufacturer(CameraManufacturer.fujifilm).length, greaterThanOrEqualTo(31));
      expect(CameraCatalog.forManufacturer(CameraManufacturer.leica).length, greaterThanOrEqualTo(29));
      expect(CameraCatalog.forManufacturer(CameraManufacturer.hasselblad).length, greaterThanOrEqualTo(23));
      expect(CameraCatalog.all.length, greaterThanOrEqualTo(180));

      final ids = CameraCatalog.all.map((c) => c.id).toSet();
      expect(ids.length, CameraCatalog.all.length);

      for (final cam in CameraCatalog.all) {
        expect(ProfileCatalog.exists(cam.defaultFilmId), isTrue,
            reason: '${cam.modelName} default film must exist');
        expect(cam.isFilmCompatible(cam.defaultFilmId), isTrue,
            reason: '${cam.modelName} default film must be compatible');
        expect(cam.compatibleFilms, isNotEmpty);
        expect(cam.frameStyleLabel, endsWith('STYLE'));
        expect(FramePreset.byId(cam.recommendedFramePresetId).id,
            cam.recommendedFramePresetId);
      }
    });

    test('Fujifilm model-specific film compatibility is accurate', () {
      final x100vi = CameraCatalog.byId('fuji_x100vi');
      final x100v = CameraCatalog.byId('fuji_x100v');
      expect(x100vi.isFilmCompatible('jp_reala_ace'), isTrue);
      expect(x100v.isFilmCompatible('jp_reala_ace'), isFalse);
      expect(x100vi.isFilmCompatible('jp_amber_nostalgia'), isTrue);
      expect(x100v.isFilmCompatible('jp_amber_nostalgia'), isFalse);
      expect(x100vi.isFilmCompatible('jp_documentary_chrome'), isTrue);
    });

    test('Leica M11 Monochrom enforces monochrome-only films', () {
      final mono = CameraCatalog.byId('leica_m11_mono');
      expect(mono.monochromeOnly, isTrue);
      for (final f in mono.compatibleFilms) {
        expect(f.mono, isTrue, reason: '${f.name} on M11 Monochrom must be B&W');
      }
      // Passing an incompatible colour film coerces cleanly to the mono default
      final cfg = CaptureConfiguration(
        camera: mono,
        film: ProfileCatalog.byId('jp_vivid_landscape'),
        frame: FramePreset.recommendedFor(mono),
        aspect: mono.recommendedAspect,
      );
      final recipe = cfg.toRecipe();
      expect(recipe.profile.mono, isTrue);
    });

    test('Medium-format 120 vs 35mm film compatibility is honest', () {
      final m6 = CameraCatalog.byId('leica_m6');
      final cm500 = CameraCatalog.byId('hassy_500cm');
      final xpan = CameraCatalog.byId('hassy_xpan');

      // 35mm-only Superia 400 is available on M6 and XPan, NOT on 120 500C/M
      expect(m6.isFilmCompatible('an_verde_400'), isTrue);
      expect(xpan.isFilmCompatible('an_verde_400'), isTrue);
      expect(cm500.isFilmCompatible('an_verde_400'), isFalse);

      // Portra 400 (available in both 35mm and 120) is on all three
      expect(m6.isFilmCompatible('an_portrait_400'), isTrue);
      expect(cm500.isFilmCompatible('an_portrait_400'), isTrue);
      expect(xpan.isFilmCompatible('an_portrait_400'), isTrue);

      // XPan recommends 65:24 panoramic and 500C/M recommends 1:1 square
      expect(xpan.recommendedAspect, AspectOption.r65x24);
      expect(cm500.recommendedAspect, AspectOption.r1x1);
    });

    test('SettingsStore migrates legacy auto mode to photo and preserves camera state', () {
      final s = AppSettings.fromJson({
        'lastMode': 'auto',
        'selectedCameraId': 'hassy_x2d100c',
        'favoriteCameraIds': ['hassy_x2d100c', 'leica_m11'],
        'lastFilmByCamera': {'fuji_x100vi': 'jp_nostalgia_negative'},
      });
      expect(s.lastMode, ShootingMode.photo);
      expect(s.selectedCameraId, 'hassy_x2d100c');
      expect(s.favoriteCameraIds, contains('hassy_x2d100c'));
      expect(s.lastFilmByCamera['fuji_x100vi'], 'jp_nostalgia_negative');
    });
  });
}
