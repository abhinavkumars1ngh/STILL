import 'dart:async';

import 'package:flutter/services.dart';

import '../color/lut3d.dart';
import '../metadata/capture_metadata.dart';
import 'camera_capabilities.dart';
import 'camera_events.dart';

class PermissionStatusInfo {
  final String camera; // granted | denied | restricted | notDetermined
  final String photoAdd;
  const PermissionStatusInfo({required this.camera, required this.photoAdd});

  bool get cameraGranted => camera == 'granted';
  bool get cameraDenied => camera == 'denied' || camera == 'restricted';

  factory PermissionStatusInfo.fromMap(Map<dynamic, dynamic> m) =>
      PermissionStatusInfo(
        camera: (m['camera'] as String?) ?? 'notDetermined',
        photoAdd: (m['photoAdd'] as String?) ?? 'notDetermined',
      );
}

class PreviewSessionInfo {
  final int textureId;
  final int width;
  final int height;
  const PreviewSessionInfo({
    required this.textureId,
    required this.width,
    required this.height,
  });

  double get aspectRatio => height == 0 ? 3 / 4 : width / height;
}

class NativeCaptureResult {
  final String originalPath;
  final String? rawPath;
  final int width;
  final int height;
  final String format; // jpeg | heif
  final String? rawFallbackReason;
  final CaptureMetadata meta;

  const NativeCaptureResult({
    required this.originalPath,
    this.rawPath,
    required this.width,
    required this.height,
    required this.format,
    this.rawFallbackReason,
    required this.meta,
  });

  factory NativeCaptureResult.fromMap(Map<dynamic, dynamic> m) =>
      NativeCaptureResult(
        originalPath: m['originalPath'] as String,
        rawPath: m['rawPath'] as String?,
        width: (m['width'] as num).toInt(),
        height: (m['height'] as num).toInt(),
        format: (m['format'] as String?) ?? 'jpeg',
        rawFallbackReason: m['rawFallbackReason'] as String?,
        meta: CaptureMetadata.fromNative(
            (m['meta'] as Map<dynamic, dynamic>?) ?? const {}),
      );
}

class DecodedImageInfo {
  final String rawPath;
  final int width;
  final int height;
  const DecodedImageInfo({
    required this.rawPath,
    required this.width,
    required this.height,
  });
}

class VideoRecordingResult {
  final String path;
  final int durationMs;
  final int width;
  final int height;
  final int fps;
  final int fileSizeBytes;
  final int droppedFrames;
  final bool hasAudio;
  final String codec;

  const VideoRecordingResult({
    required this.path,
    required this.durationMs,
    required this.width,
    required this.height,
    required this.fps,
    required this.fileSizeBytes,
    required this.droppedFrames,
    required this.hasAudio,
    required this.codec,
  });

  factory VideoRecordingResult.fromMap(Map<dynamic, dynamic> m) =>
      VideoRecordingResult(
        path: (m['path'] as String?) ?? '',
        durationMs: (m['durationMs'] as num?)?.toInt() ?? 0,
        width: (m['width'] as num?)?.toInt() ?? 0,
        height: (m['height'] as num?)?.toInt() ?? 0,
        fps: (m['fps'] as num?)?.toInt() ?? 30,
        fileSizeBytes: (m['fileSizeBytes'] as num?)?.toInt() ?? 0,
        droppedFrames: (m['droppedFrames'] as num?)?.toInt() ?? 0,
        hasAudio: m['hasAudio'] == true,
        codec: (m['codec'] as String?) ?? 'h264',
      );
}

class DeviceStatusInfo {
  final String thermal; // nominal | fair | serious | critical
  final int freeBytes;
  final bool lowPower;
  const DeviceStatusInfo({
    required this.thermal,
    required this.freeBytes,
    required this.lowPower,
  });

  bool get isStorageLow => freeBytes > 0 && freeBytes < 200 * 1024 * 1024;
  bool get isStorageCritical => freeBytes > 0 && freeBytes < 60 * 1024 * 1024;
  bool get isHot => thermal == 'serious' || thermal == 'critical';
}

/// Typed Dart bridge over `app.still/camera` and `app.still/camera/events`.
class NativeCameraBridge {
  static const MethodChannel _method = MethodChannel('app.still/camera');
  static const EventChannel _events = EventChannel('app.still/camera/events');

  Stream<CameraEvent>? _eventStream;

  Stream<CameraEvent> get events => _eventStream ??= _events
      .receiveBroadcastStream()
      .map(CameraEvent.fromNative)
      .where((e) => e != null)
      .cast<CameraEvent>();

  Future<PermissionStatusInfo> getPermissionStatus() async {
    final res = await _method.invokeMapMethod<dynamic, dynamic>('getPermissionStatus');
    return PermissionStatusInfo.fromMap(res ?? const {});
  }

  Future<PermissionStatusInfo> requestPermission() async {
    final res = await _method.invokeMapMethod<dynamic, dynamic>('requestPermission');
    return PermissionStatusInfo.fromMap(res ?? const {});
  }

  Future<void> openSettings() => _method.invokeMethod<void>('openSettings');

  Future<DeviceCameraCapabilities> getCapabilities() async {
    final res = await _method.invokeMapMethod<dynamic, dynamic>('getCapabilities');
    return DeviceCameraCapabilities.fromMap(res ?? const {});
  }

  Future<PreviewSessionInfo> start({
    required String cameraId,
    String quality = 'balanced',
    bool highRes = false,
  }) async {
    final res = await _method.invokeMapMethod<dynamic, dynamic>('start', {
      'cameraId': cameraId,
      'quality': quality,
      'highRes': highRes,
    });
    if (res == null) {
      throw PlatformException(code: 'no_camera', message: 'Empty start response');
    }
    return PreviewSessionInfo(
      textureId: (res['textureId'] as num).toInt(),
      width: (res['width'] as num).toInt(),
      height: (res['height'] as num).toInt(),
    );
  }

  Future<void> stop() => _method.invokeMethod<void>('stop');

  Future<void> setLut({
    required Lut3D lut,
    required double vignette,
    required double vignetteFeather,
    bool enabled = true,
  }) =>
      _method.invokeMethod<void>('setLut', {
        'size': lut.size,
        'data': lut.toRgba8(),
        'vignette': vignette,
        'vignetteFeather': vignetteFeather,
        'enabled': enabled,
      });

  Future<Map<dynamic, dynamic>> setControls({
    String? exposureMode,
    double? iso,
    int? exposureNs,
    double? exposureBias,
    String? focusMode,
    double? focusDistance,
    String? wbMode,
    double? kelvin,
    double? tint,
    double? zoom,
  }) async {
    final args = <String, dynamic>{
      'exposureMode': ?exposureMode,
      'iso': ?iso,
      'exposureNs': ?exposureNs,
      'exposureBias': ?exposureBias,
      'focusMode': ?focusMode,
      'focusDistance': ?focusDistance,
      'wbMode': ?wbMode,
      'kelvin': ?kelvin,
      'tint': ?tint,
      'zoom': ?zoom,
    };
    final res = await _method.invokeMapMethod<dynamic, dynamic>('setControls', args);
    return res ?? const {};
  }

  Future<void> tapToFocus({
    required double x,
    required double y,
    bool lock = false,
  }) =>
      _method.invokeMethod<void>('tapToFocus', {'x': x, 'y': y, 'lock': lock});

  Future<void> setAeAfLock(bool lock) =>
      _method.invokeMethod<void>('setAeAfLock', {'lock': lock});

  Future<NativeCaptureResult> capture({
    required String dir,
    required String format,
    required bool raw,
    required String flash,
    required bool mirrorFront,
    double quality = 0.95,
  }) async {
    final res = await _method.invokeMapMethod<dynamic, dynamic>('capture', {
      'dir': dir,
      'format': format,
      'raw': raw,
      'flash': flash,
      'mirrorFront': mirrorFront,
      'quality': quality,
    });
    if (res == null) {
      throw PlatformException(code: 'capture_failed', message: 'Null capture response');
    }
    return NativeCaptureResult.fromMap(res);
  }

  Future<DecodedImageInfo> decodeUpright({
    required String path,
    int? maxDimension,
  }) async {
    final res = await _method.invokeMapMethod<dynamic, dynamic>('decodeUpright', {
      'path': path,
      'maxDimension': ?maxDimension,
    });
    if (res == null) {
      throw PlatformException(code: 'io_error', message: 'Null decodeUpright response');
    }
    return DecodedImageInfo(
      rawPath: res['rawPath'] as String,
      width: (res['width'] as num).toInt(),
      height: (res['height'] as num).toInt(),
    );
  }

  Future<String> encodeImage({
    required String rawPath,
    required int width,
    required int height,
    required String format,
    required double quality,
    String? exifSourcePath,
    required String outPath,
    String software = 'STILL.',
  }) async {
    final res = await _method.invokeMapMethod<dynamic, dynamic>('encodeImage', {
      'rawPath': rawPath,
      'width': width,
      'height': height,
      'format': format,
      'quality': quality,
      'exifSourcePath': ?exifSourcePath,
      'outPath': outPath,
      'software': software,
    });
    return (res?['path'] as String?) ?? outPath;
  }

  Future<bool> saveToLibrary({
    required String path,
    required String mime,
    String? rawDngPath,
    String album = 'STILL.',
  }) async {
    final res = await _method.invokeMapMethod<dynamic, dynamic>('saveToLibrary', {
      'path': path,
      'mime': mime,
      'rawDngPath': ?rawDngPath,
      'album': album,
    });
    return res?['ok'] == true;
  }

  Future<void> playShutterSound() => _method.invokeMethod<void>('playShutterSound');

  Future<DeviceStatusInfo> getDeviceStatus() async {
    final res = await _method.invokeMapMethod<dynamic, dynamic>('getDeviceStatus');
    return DeviceStatusInfo(
      thermal: (res?['thermal'] as String?) ?? 'nominal',
      freeBytes: (res?['freeBytes'] as num?)?.toInt() ?? 0,
      lowPower: res?['lowPower'] == true,
    );
  }

  Future<bool> requestAudioPermission() async {
    final res =
        await _method.invokeMapMethod<dynamic, dynamic>('requestAudioPermission');
    return res?['granted'] == true;
  }

  Future<void> setTorch(bool on) =>
      _method.invokeMethod<void>('setTorch', {'on': on});

  Future<void> setVideoStabilization(String mode) =>
      _method.invokeMethod<void>('setVideoStabilization', {'mode': mode});

  Future<Map<dynamic, dynamic>> startVideoRecording({
    required String outPath,
    required int width,
    required int height,
    required int fps,
    required String codec, // 'h264' | 'hevc'
    required bool audio,
    required String stabilization, // 'off' | 'standard' | 'cinematic'
    required bool mirrorFront,
  }) async {
    final res = await _method.invokeMapMethod<dynamic, dynamic>(
      'startVideoRecording',
      {
        'outPath': outPath,
        'width': width,
        'height': height,
        'fps': fps,
        'codec': codec,
        'audio': audio,
        'stabilization': stabilization,
        'mirrorFront': mirrorFront,
      },
    );
    return res ?? const {};
  }

  Future<VideoRecordingResult> stopVideoRecording() async {
    final res =
        await _method.invokeMapMethod<dynamic, dynamic>('stopVideoRecording');
    if (res == null) {
      throw PlatformException(
        code: 'video_stop_failed',
        message: 'Empty stopVideoRecording response',
      );
    }
    return VideoRecordingResult.fromMap(res);
  }

  Future<bool> saveVideoToLibrary({
    required String path,
    String album = 'STILL.',
  }) async {
    final res = await _method.invokeMapMethod<dynamic, dynamic>(
      'saveVideoToLibrary',
      {'path': path, 'album': album},
    );
    return res?['ok'] == true;
  }
}
