import 'package:flutter_test/flutter_test.dart';
import 'package:still/core/camera/camera_capabilities.dart';
import 'package:still/core/camera/camera_events.dart';
import 'package:still/core/camera_profiles/camera_catalog.dart';
import 'package:still/core/storage/settings_store.dart';

void main() {
  group('Selective Video Capability & Pro Modes (v1.4.0)', () {
    test('video support is accurately assigned per real camera specification', () {
      // Verified video-capable digital cameras
      for (final id in [
        'fuji_x100vi',
        'fuji_xt5',
        'fuji_gfx100ii',
        'leica_q3',
        'leica_sl3',
        'nikon_z8',
        'canon_r5',
        'hassy_h6d100c',
      ]) {
        final cam = CameraCatalog.byId(id);
        expect(cam.supportsVideo, isTrue, reason: '${cam.modelName} supports video');
        expect(cam.supportsProVideo, isTrue);
      }

      // Dedicated stills-only digital cameras & analogue film cameras
      for (final id in [
        'leica_m11',
        'leica_m11_mono',
        'leica_m10',
        'hassy_x2d100c',
        'hassy_907x',
        'hassy_205fcc',
        'leica_m6',
        'mamiya_rz67_proii',
        'rollei_28f',
        'polaroid_sx70',
      ]) {
        final cam = CameraCatalog.byId(id);
        expect(cam.supportsVideo, isFalse, reason: '${cam.modelName} is stills-only');
        expect(cam.videoCapabilityNote, isNotEmpty);
      }
    });

    test('CameraLensInfo parses hardware video capability matrix & EV support honestly', () {
      final lens = CameraLensInfo.fromMap({
        'id': '0',
        'position': 'back',
        'label': 'Wide 26mm',
        'lensKind': 'wide',
        'minIso': 50,
        'maxIso': 3200,
        'minExposureNs': 100000,
        'maxExposureNs': 500000000,
        'exposureBiasMin': -2.0,
        'exposureBiasMax': 2.0,
        'exposureBiasStep': 0.1,
        'manualExposure': true,
        'manualFocus': true,
        'manualWhiteBalance': true,
        'flash': true,
        'torch': true,
        'raw': true,
        'heif': true,
        'zoomMin': 1.0,
        'zoomMax': 5.0,
        'stabilization': true,
        'videoModes': [
          {'label': '720p', 'width': 1280, 'height': 720, 'fps': [24, 30, 60]},
          {'label': '1080p', 'width': 1920, 'height': 1080, 'fps': [24, 30, 60]},
          {'label': '4K', 'width': 3840, 'height': 2160, 'fps': [24, 30]},
        ],
        'videoStabilizationModes': ['off', 'standard', 'cinematic'],
        'videoCodecs': ['h264', 'hevc'],
      });

      expect(lens.supportsEv, isTrue);
      expect(lens.supportsVideo, isTrue);
      expect(lens.torch, isTrue);
      expect(lens.videoModeFor('4K')?.fps, [24, 30]);
      expect(lens.videoModeFor('8K')?.label, '1080p'); // honest fallback
      expect(lens.videoCodecs, containsAll(['h264', 'hevc']));
    });

    test('AppSettings persists video & creative override preferences cleanly', () {
      const orig = AppSettings(
        videoResolution: '4K',
        videoFps: 24,
        videoCodec: 'hevc',
        videoAudioEnabled: false,
        videoStabilization: 'cinematic',
        creativeVideoOverride: true,
      );
      final restored = AppSettings.fromJson(orig.toJson());
      expect(restored.videoResolution, '4K');
      expect(restored.videoFps, 24);
      expect(restored.videoCodec, 'hevc');
      expect(restored.videoAudioEnabled, isFalse);
      expect(restored.videoStabilization, 'cinematic');
      expect(restored.creativeVideoOverride, isTrue);
    });

    test('CameraEvent parses audioLevel and videoStatus native events', () {
      final a = CameraEvent.fromNative({
        'type': 'audioLevel',
        'db': -18.5,
        'peakDb': -9.2,
      });
      expect(a, isA<AudioLevelEvent>());
      expect((a as AudioLevelEvent).db, closeTo(-18.5, 0.01));

      final v = CameraEvent.fromNative({
        'type': 'videoStatus',
        'state': 'recording',
        'durationMs': 4200,
        'droppedFrames': 0,
      });
      expect(v, isA<VideoStatusEvent>());
      expect((v as VideoStatusEvent).state, 'recording');
    });

    test('Galaxy S21 3-rear-camera capability model orders 0.5x -> 1x -> 3x 64MP hybrid cleanly', () {
      final caps = DeviceCameraCapabilities.fromMap({
        'platform': 'android',
        'cameras': [
          {
            'id': '0',
            'position': 'back',
            'label': 'Back Wide 26mm',
            'lensKind': 'wide',
            'focalLength35mm': 26.0,
            'maxPhotoWidth': 4000,
            'maxPhotoHeight': 3000,
            'maxJpegMegapixels': 12.0,
            'oisAvailable': true,
            'stabilization': true,
          },
          {
            'id': '0:2',
            'openId': '0',
            'physicalId': '2',
            'isPhysicalSubCamera': true,
            'position': 'back',
            'label': 'Back Ultra-wide 13mm',
            'lensKind': 'ultraWide',
            'focalLength35mm': 13.0,
            'maxPhotoWidth': 4000,
            'maxPhotoHeight': 3000,
            'maxJpegMegapixels': 12.0,
          },
          {
            'id': '0:5',
            'openId': '0',
            'physicalId': '5',
            'isPhysicalSubCamera': true,
            'position': 'back',
            'label': 'Back 64MP Tele/Hybrid 28mm',
            'lensKind': 'highResTele',
            'focalLength35mm': 28.0,
            'maxPhotoWidth': 9248,
            'maxPhotoHeight': 6936,
            'standardPhotoWidth': 4000,
            'standardPhotoHeight': 3000,
            'maxJpegMegapixels': 64.1,
            'supportsHighResCapture': true,
            'oisAvailable': true,
            'stabilization': true,
          },
        ],
      });

      final stops = caps.orderedRearStops;
      expect(stops.map((c) => c.shortFocalLabel).toList(), ['0.5×', '1×', '3×']);
      expect(caps.teleBack?.id, '0:5');
      expect(caps.teleBack?.isHighResTele, isTrue);
      expect(caps.teleBack?.supportsHighResCapture, isTrue);
      expect(caps.teleBack?.hybridSubtitle, '64MP · HYBRID');
      expect(caps.teleBack?.highResLabel, '64MP');
      expect(caps.teleBack?.oisAvailable, isTrue);
    });
  });
}
