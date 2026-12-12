import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

enum GridOverlay { none, thirds, golden, crosshair }

enum ShootingMode { photo, film, manual }

/// Media capture mode: still photography vs GPU-graded video recording.
enum CaptureMedia { photo, video }

/// Control tier: everyday Film mode (with EV & basic controls) vs Pro manual mode.
enum ControlTier { film, pro }

enum VirtualRollMode { off, exp24, exp36 }

extension VirtualRollModeExt on VirtualRollMode {
  int? get limit => switch (this) {
    VirtualRollMode.off => null,
    VirtualRollMode.exp24 => 24,
    VirtualRollMode.exp36 => 36,
  };
  String get label => switch (this) {
    VirtualRollMode.off => 'Unlimited',
    VirtualRollMode.exp24 => '24 Exposures',
    VirtualRollMode.exp36 => '36 Exposures',
  };
}

class AppSettings {
  final Map<String, dynamic> library;
  final String captureFormat; // 'jpeg' | 'heif'
  final bool captureRaw;
  final bool retainOriginal;
  final bool saveBothFramedAndUnframed;
  final bool autoSaveToLibrary;
  final bool autoRecommendedFrame;
  final bool shutterSound;
  final bool haptics;
  final bool mirrorFront;
  final String previewQuality; // 'auto' | 'high' | 'balanced' | 'low'
  final GridOverlay grid;
  final bool showLevel;
  final bool showHistogram;
  final bool showZebra;
  final bool showFocusPeaking;
  final bool cameraExperiences;
  final String videoResolution; // '720p' | '1080p' | '4K'
  final int videoFps; // 24 | 25 | 30 | 60
  final String videoCodec; // 'h264' | 'hevc'
  final bool videoAudioEnabled;
  final String videoStabilization; // 'off' | 'standard' | 'cinematic'
  final bool creativeVideoOverride;
  final bool highResCapture;
  final VirtualRollMode virtualRoll;
  final String defaultSignature;
  final ShootingMode lastMode;
  final String lastRecipeId;
  final String selectedCameraId;
  final List<String> favoriteCameraIds;
  final Map<String, String> lastFilmByCamera;

  const AppSettings({
    this.library = const {},
    this.captureFormat = 'jpeg',
    this.captureRaw = false,
    this.retainOriginal = true,
    this.saveBothFramedAndUnframed = false,
    this.autoSaveToLibrary = true,
    this.autoRecommendedFrame = true,
    this.shutterSound = true,
    this.haptics = true,
    this.mirrorFront = true,
    this.previewQuality = 'auto',
    this.grid = GridOverlay.none,
    this.showLevel = false,
    this.showHistogram = false,
    this.showZebra = false,
    this.showFocusPeaking = false,
    this.cameraExperiences = true,
    this.videoResolution = '1080p',
    this.videoFps = 30,
    this.videoCodec = 'h264',
    this.videoAudioEnabled = true,
    this.videoStabilization = 'standard',
    this.creativeVideoOverride = false,
    this.highResCapture = false,
    this.virtualRoll = VirtualRollMode.off,
    this.defaultSignature = 'STILL.',
    this.lastMode = ShootingMode.film,
    this.lastRecipeId = 'builtin_jp_documentary_chrome',
    this.selectedCameraId = 'fuji_x100vi',
    this.favoriteCameraIds = const [
      'fuji_x100vi',
      'leica_m11',
      'hassy_x2d100c',
    ],
    this.lastFilmByCamera = const {},
  });

  AppSettings copyWith({
    Map<String, dynamic>? library,
    String? captureFormat,
    bool? captureRaw,
    bool? retainOriginal,
    bool? saveBothFramedAndUnframed,
    bool? autoSaveToLibrary,
    bool? autoRecommendedFrame,
    bool? shutterSound,
    bool? haptics,
    bool? mirrorFront,
    String? previewQuality,
    GridOverlay? grid,
    bool? showLevel,
    bool? showHistogram,
    bool? showZebra,
    bool? showFocusPeaking,
    bool? cameraExperiences,
    String? videoResolution,
    int? videoFps,
    String? videoCodec,
    bool? videoAudioEnabled,
    String? videoStabilization,
    bool? creativeVideoOverride,
    bool? highResCapture,
    VirtualRollMode? virtualRoll,
    String? defaultSignature,
    ShootingMode? lastMode,
    String? lastRecipeId,
    String? selectedCameraId,
    List<String>? favoriteCameraIds,
    Map<String, String>? lastFilmByCamera,
  }) => AppSettings(
    library: library ?? this.library,
    captureFormat: captureFormat ?? this.captureFormat,
    captureRaw: captureRaw ?? this.captureRaw,
    retainOriginal: retainOriginal ?? this.retainOriginal,
    saveBothFramedAndUnframed:
        saveBothFramedAndUnframed ?? this.saveBothFramedAndUnframed,
    autoSaveToLibrary: autoSaveToLibrary ?? this.autoSaveToLibrary,
    autoRecommendedFrame: autoRecommendedFrame ?? this.autoRecommendedFrame,
    shutterSound: shutterSound ?? this.shutterSound,
    haptics: haptics ?? this.haptics,
    mirrorFront: mirrorFront ?? this.mirrorFront,
    previewQuality: previewQuality ?? this.previewQuality,
    grid: grid ?? this.grid,
    showLevel: showLevel ?? this.showLevel,
    showHistogram: showHistogram ?? this.showHistogram,
    showZebra: showZebra ?? this.showZebra,
    showFocusPeaking: showFocusPeaking ?? this.showFocusPeaking,
    cameraExperiences: cameraExperiences ?? this.cameraExperiences,
    videoResolution: videoResolution ?? this.videoResolution,
    videoFps: videoFps ?? this.videoFps,
    videoCodec: videoCodec ?? this.videoCodec,
    videoAudioEnabled: videoAudioEnabled ?? this.videoAudioEnabled,
    videoStabilization: videoStabilization ?? this.videoStabilization,
    creativeVideoOverride:
        creativeVideoOverride ?? this.creativeVideoOverride,
    highResCapture: highResCapture ?? this.highResCapture,
    virtualRoll: virtualRoll ?? this.virtualRoll,
    defaultSignature: defaultSignature ?? this.defaultSignature,
    lastMode: lastMode ?? this.lastMode,
    lastRecipeId: lastRecipeId ?? this.lastRecipeId,
    selectedCameraId: selectedCameraId ?? this.selectedCameraId,
    favoriteCameraIds: favoriteCameraIds ?? this.favoriteCameraIds,
    lastFilmByCamera: lastFilmByCamera ?? this.lastFilmByCamera,
  );

  Map<String, dynamic> toJson() => {
    'library': library,
    'captureFormat': captureFormat,
    'captureRaw': captureRaw,
    'retainOriginal': retainOriginal,
    'saveBothFramedAndUnframed': saveBothFramedAndUnframed,
    'autoSaveToLibrary': autoSaveToLibrary,
    'autoRecommendedFrame': autoRecommendedFrame,
    'shutterSound': shutterSound,
    'haptics': haptics,
    'mirrorFront': mirrorFront,
    'previewQuality': previewQuality,
    'grid': grid.name,
    'showLevel': showLevel,
    'showHistogram': showHistogram,
    'showZebra': showZebra,
    'showFocusPeaking': showFocusPeaking,
    'cameraExperiences': cameraExperiences,
    'videoResolution': videoResolution,
    'videoFps': videoFps,
    'videoCodec': videoCodec,
    'videoAudioEnabled': videoAudioEnabled,
    'videoStabilization': videoStabilization,
    'creativeVideoOverride': creativeVideoOverride,
    'highResCapture': highResCapture,
    'virtualRoll': virtualRoll.name,
    'defaultSignature': defaultSignature,
    'lastMode': lastMode.name,
    'lastRecipeId': lastRecipeId,
    'selectedCameraId': selectedCameraId,
    'favoriteCameraIds': favoriteCameraIds,
    'lastFilmByCamera': lastFilmByCamera,
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) {
    const d = AppSettings();
    final modeRaw = j['lastMode'] as String?;
    final parsedMode = modeRaw == 'auto'
        ? ShootingMode.photo
        : ShootingMode.values.firstWhere(
            (m) => m.name == modeRaw,
            orElse: () => d.lastMode,
          );
    final favs =
        (j['favoriteCameraIds'] as List?)?.whereType<String>().toList() ??
        d.favoriteCameraIds;
    final lastFilms = <String, String>{};
    if (j['lastFilmByCamera'] is Map) {
      (j['lastFilmByCamera'] as Map).forEach((k, v) {
        if (k is String && v is String) lastFilms[k] = v;
      });
    }
    return AppSettings(
      library: Map<String, dynamic>.from(j['library'] as Map? ?? {}),
      captureFormat: (j['captureFormat'] as String?) ?? d.captureFormat,
      captureRaw: j['captureRaw'] as bool? ?? d.captureRaw,
      retainOriginal: j['retainOriginal'] as bool? ?? d.retainOriginal,
      saveBothFramedAndUnframed:
          j['saveBothFramedAndUnframed'] as bool? ??
          d.saveBothFramedAndUnframed,
      autoSaveToLibrary: j['autoSaveToLibrary'] as bool? ?? d.autoSaveToLibrary,
      autoRecommendedFrame:
          j['autoRecommendedFrame'] as bool? ?? d.autoRecommendedFrame,
      shutterSound: j['shutterSound'] as bool? ?? d.shutterSound,
      haptics: j['haptics'] as bool? ?? d.haptics,
      mirrorFront: j['mirrorFront'] as bool? ?? d.mirrorFront,
      previewQuality: (j['previewQuality'] as String?) ?? d.previewQuality,
      grid: GridOverlay.values.firstWhere(
        (g) => g.name == j['grid'],
        orElse: () => d.grid,
      ),
      showLevel: j['showLevel'] as bool? ?? d.showLevel,
      showHistogram: j['showHistogram'] as bool? ?? d.showHistogram,
      showZebra: j['showZebra'] as bool? ?? d.showZebra,
      showFocusPeaking: j['showFocusPeaking'] as bool? ?? d.showFocusPeaking,
      cameraExperiences:
          j['cameraExperiences'] as bool? ?? d.cameraExperiences,
      videoResolution:
          (j['videoResolution'] as String?) ?? d.videoResolution,
      videoFps: (j['videoFps'] as num?)?.toInt() ?? d.videoFps,
      videoCodec: (j['videoCodec'] as String?) ?? d.videoCodec,
      videoAudioEnabled:
          j['videoAudioEnabled'] as bool? ?? d.videoAudioEnabled,
      videoStabilization:
          (j['videoStabilization'] as String?) ?? d.videoStabilization,
      creativeVideoOverride:
          j['creativeVideoOverride'] as bool? ?? d.creativeVideoOverride,
      highResCapture: j['highResCapture'] as bool? ?? d.highResCapture,
      virtualRoll: VirtualRollMode.values.firstWhere(
        (v) => v.name == j['virtualRoll'],
        orElse: () => d.virtualRoll,
      ),
      defaultSignature:
          (j['defaultSignature'] as String?) ?? d.defaultSignature,
      lastMode: parsedMode,
      lastRecipeId: (j['lastRecipeId'] as String?) ?? d.lastRecipeId,
      selectedCameraId:
          (j['selectedCameraId'] as String?) ?? d.selectedCameraId,
      favoriteCameraIds: favs,
      lastFilmByCamera: lastFilms,
    );
  }
}

class SettingsStore extends ChangeNotifier {
  final Directory rootDir;
  AppSettings _settings = const AppSettings();
  Future<void> _writes = Future<void>.value();

  SettingsStore(this.rootDir);

  AppSettings get settings => _settings;
  File get _file => File('${rootDir.path}/settings.json');

  Future<void> init() async {
    if (!await rootDir.exists()) {
      await rootDir.create(recursive: true);
    }
    if (await _file.exists()) {
      try {
        final raw = jsonDecode(await _file.readAsString());
        if (raw is Map<String, dynamic>) {
          _settings = AppSettings.fromJson(raw);
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> update(
    AppSettings Function(AppSettings current) transform,
  ) async {
    _settings = transform(_settings);
    notifyListeners();
    final text = const JsonEncoder.withIndent('  ').convert(_settings.toJson());
    _writes = _writes.catchError((_) {}).then((_) async {
      await rootDir.create(recursive: true);
      final temporary = File('${_file.path}.tmp');
      await temporary.writeAsString(text, flush: true);
      await temporary.rename(_file.path);
    });
    await _writes;
  }
}
