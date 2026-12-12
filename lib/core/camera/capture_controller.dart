import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../camera_profiles/camera_catalog.dart';
import '../camera_profiles/camera_manufacturer.dart';
import '../camera_profiles/camera_profile.dart';
import '../camera_profiles/capture_configuration.dart';
import '../camera_profiles/frame_preset.dart';
import '../camera_profiles/iconic_kits.dart';
import '../color/lut_manager.dart';
import '../film/film_profile.dart';
import '../film/pixel_pipeline.dart';
import '../film/profile_catalog.dart';
import '../film/recipe.dart';
import '../frame/frame_renderer.dart';
import '../frame/frame_settings.dart';
import '../storage/film_roll_store.dart';
import '../storage/recipe_store.dart';
import '../storage/settings_store.dart';
import 'camera_capabilities.dart';
import 'camera_events.dart';
import 'frame_analysis.dart';
import 'native_camera.dart';

enum FlashMode { off, auto, on }

/// Central controller for the STILL. camera session, manual controls, live LUT
/// pipeline, full-resolution capture queue, and non-destructive reprocessing.
class CameraController extends ChangeNotifier {
  final NativeCameraBridge bridge;
  final LutManager lutManager;
  final RecipeStore recipeStore;
  final FilmRollStore filmRollStore;
  final SettingsStore settingsStore;

  PermissionStatusInfo permission = const PermissionStatusInfo(
    camera: 'notDetermined',
    photoAdd: 'notDetermined',
  );
  DeviceCameraCapabilities? capabilities;
  CameraLensInfo? activeLens;
  PreviewSessionInfo? preview;

  final Map<String, String> hardwareChecks = {};
  String? lastCaptureHardwareId;
  bool initialized = false;
  bool starting = false;
  bool capturing = false;
  int processingCount = 0;
  String? errorMessage;
  String? statusBanner;

  List<String> get favoriteFilms => List<String>.from(
    settingsStore.settings.library['favorites'] as List? ?? [],
  );
  List<String> get recentFilms => List<String>.from(
    settingsStore.settings.library['recent'] as List? ?? [],
  );
  List<Map<String, dynamic>> get savedKits =>
      (settingsStore.settings.library['kits'] as List? ?? [])
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList();
  Future<void> toggleFavoriteFilm(String id) async {
    final ids = favoriteFilms;
    ids.contains(id) ? ids.remove(id) : ids.add(id);
    await settingsStore.update(
      (s) => s.copyWith(library: {...s.library, 'favorites': ids}),
    );
    notifyListeners();
  }

  Future<void> rememberKit() async {
    await settingsStore.update(
      (s) => s.copyWith(
        library: {
          ...s.library,
          'last_${activeCamera.id}': activeRecipe.toJson(),
        },
      ),
    );
  }

  Future<void> saveKit(String name) async {
    final kits = savedKits
      ..add({
        'name': name,
        'camera': activeCamera.id,
        'recipe': activeRecipe.toJson(),
      });
    await settingsStore.update(
      (s) => s.copyWith(library: {...s.library, 'kits': kits}),
    );
    notifyListeners();
  }

  Future<void> deleteKit(int index) async {
    final kits = savedKits..removeAt(index);
    await settingsStore.update(
      (s) => s.copyWith(library: {...s.library, 'kits': kits}),
    );
    notifyListeners();
  }

  Future<void> applyKit(Map<String, dynamic> kit) async {
    await selectCamera(CameraCatalog.byId(kit['camera'] as String));
    final recipe = FilmRecipe.fromJson(
      Map<String, dynamic>.from(kit['recipe'] as Map),
    );
    if (!activeCamera.isFilmCompatible(recipe.baseProfileId)) return;
    activeFilm = recipe.profile;
    await updateActiveRecipe(recipe);
    await rememberKit();
  }

  /// Applies a curated [IconicKit] in one tap: selects the camera body,
  /// compatible film stock/profile, native aspect ratio, and recommended frame.
  Future<void> applyIconicKit(IconicKit kit) async {
    final camera = kit.camera;
    await selectCamera(camera);
    final film = ProfileCatalog.byId(kit.filmId);
    if (camera.isFilmCompatible(film.id)) {
      await selectFilm(film);
    }
    final frame = FramePreset.byId(kit.framePresetId).settings.copyWith(
      signature: settingsStore.settings.defaultSignature,
      styleLabel: camera.frameStyleLabel,
    );
    final updated = activeRecipe.copyWith(
      aspect: kit.aspect,
      frame: frame,
    );
    await updateActiveRecipe(updated);
    showBanner('${kit.title} · ${camera.shortModelName}');
  }

  // Shooting state
  ShootingMode mode = ShootingMode.film;
  CaptureMedia media = CaptureMedia.photo;
  late CameraProfile activeCamera;
  late FilmProfile activeFilm;
  late FilmRecipe activeRecipe;
  bool _userOverrodeFrame = false;
  String? activeImportedLutId;
  FlashMode flashMode = FlashMode.off;
  bool torchOn = false;
  int timerSeconds = 0; // 0, 3, 10
  int timerCountdown = 0;

  // Video recording state
  bool isRecording = false;
  int recordingElapsedSeconds = 0;
  double audioLevelDb = -60.0;
  double audioPeakDb = -60.0;
  VideoRecordingResult? lastVideoResult;
  Timer? _recordingTimer;

  bool get isVideoMode => media == CaptureMedia.video;
  bool get isProMode => mode == ShootingMode.manual;
  bool get activeCameraAllowsVideo =>
      activeCamera.supportsVideo ||
      settingsStore.settings.creativeVideoOverride;
  bool get canRecordVideo =>
      activeCameraAllowsVideo && (activeLens?.supportsVideo ?? false);
  String get recommended180Shutter =>
      '1/${settingsStore.settings.videoFps * 2}s';
  String get recordingElapsedLabel {
    final m = (recordingElapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (recordingElapsedSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  // Manual controls state
  bool manualExposure = false;
  double manualIso = 100;
  int manualExposureNs = 4000000; // 1/250s
  double exposureBias = 0.0;
  bool manualFocus = false;
  double manualFocusDistance = 0.5;
  bool manualWb = false;
  double manualKelvin = 5500;
  double manualTint = 0;
  bool aeAfLocked = false;
  double zoom = 1.0;
  double _confirmedZoom = 1.0;
  Timer? _zoomTimer;
  double? _pendingZoom;
  bool _sendingZoom = false;
  bool _disposed = false;
  int _zoomSession = 0;

  double get zoomMin => activeLens?.zoomMin ?? 1.0;
  double get zoomMax => activeLens?.zoomMax ?? 1.0;
  bool get canZoom =>
      preview != null &&
      !starting &&
      !capturing &&
      zoomMin.isFinite &&
      zoomMax.isFinite &&
      zoomMin > 0 &&
      zoomMax > zoomMin;

  /// Hardware-honest zoom presets derived strictly from [zoomMin]..[zoomMax].
  List<double> get zoomPresets {
    final presets = <double>[];
    if (zoomMin <= 0.65) presets.add(0.5);
    if (1.0 >= zoomMin && 1.0 <= zoomMax) presets.add(1.0);
    if (2.0 >= zoomMin && 2.0 <= zoomMax) presets.add(2.0);
    if (3.0 >= zoomMin && 3.0 <= zoomMax) presets.add(3.0);
    if (presets.isEmpty) presets.add(zoomMin);
    return presets;
  }

  /// True when magnifying digitally on a single-lens camera (never advertised as optical).
  bool get isDigitalZoomActive =>
      zoom > 1.05 &&
      (activeLens?.isFront == true ||
          (capabilities?.backCameras.length ?? 1) <= 1);

  /// Coalesce gestures and serialize channel writes so older requests cannot
  /// overwrite the final pinch/slider position.
  void setZoom(double value) {
    if (!canZoom || !value.isFinite || _disposed) return;
    zoom = value.clamp(zoomMin, zoomMax);
    _pendingZoom = zoom;
    notifyListeners();
    _zoomTimer ??= Timer(const Duration(milliseconds: 32), _sendZoom);
  }

  Future<void> _sendZoom() async {
    _zoomTimer = null;
    if (_sendingZoom || _pendingZoom == null || _disposed) return;
    final requested = _pendingZoom!;
    final session = _zoomSession;
    _pendingZoom = null;
    _sendingZoom = true;
    try {
      final result = await bridge.setControls(zoom: requested);
      if (!_disposed && session == _zoomSession) {
        final applied = result['applied'];
        final actual = applied is Map ? applied['zoom'] : result['zoom'];
        if (actual is num && actual.toDouble().isFinite) {
          _confirmedZoom = actual.toDouble().clamp(zoomMin, zoomMax);
          if (_pendingZoom == null) {
            zoom = _confirmedZoom;
            notifyListeners();
          }
        }
      }
    } on PlatformException catch (e) {
      if (!_disposed && session == _zoomSession) {
        if (_pendingZoom == null) zoom = _confirmedZoom;
        showBanner(e.message ?? 'Zoom could not be changed.');
      }
    } finally {
      _sendingZoom = false;
      if (!_disposed && _pendingZoom != null) {
        _zoomTimer ??= Timer(const Duration(milliseconds: 32), _sendZoom);
      }
    }
  }

  void _cancelZoomUpdates() {
    _zoomSession++;
    _zoomTimer?.cancel();
    _zoomTimer = null;
    _pendingZoom = null;
  }

  // Live telemetry from EventChannel
  ExposureTelemetryEvent telemetry = const ExposureTelemetryEvent();
  LevelEvent level = const LevelEvent(roll: 0, pitch: 0);
  int uiRotationDegrees = 0;
  String focusState = 'focused';
  String thermalState = 'nominal';
  bool lowStorageWarning = false;
  FrameAnalysisResult? analysis;
  Offset? focusPoint; // normalised 0..1

  StreamSubscription<CameraEvent>? _eventSub;
  Timer? _focusReticleTimer;
  Timer? _bannerTimer;
  Timer? _countdownTimer;
  Future<void> _processingQueue = Future<void>.value();
  String? _lastUploadedLutKey;

  CameraController({
    required this.bridge,
    required this.lutManager,
    required this.recipeStore,
    required this.filmRollStore,
    required this.settingsStore,
  }) {
    final s = settingsStore.settings;
    mode = s.lastMode;
    activeCamera = CameraCatalog.byId(s.selectedCameraId);
    final savedFilmId = s.lastFilmByCamera[activeCamera.id];
    final resolvedFilmId =
        (savedFilmId != null && activeCamera.isFilmCompatible(savedFilmId))
        ? savedFilmId
        : activeCamera.defaultFilmId;
    activeFilm = ProfileCatalog.byId(resolvedFilmId);
    final initialFrame = FramePreset.recommendedFor(
      activeCamera,
      signature: s.defaultSignature,
    );
    activeRecipe = CaptureConfiguration(
      camera: activeCamera,
      film: activeFilm,
      frame: initialFrame,
      aspect: activeCamera.recommendedAspect,
    ).toRecipe();
  }

  Future<void> init() async {
    _cancelZoomUpdates();
    starting = true;
    errorMessage = null;
    notifyListeners();
    try {
      permission = await bridge.getPermissionStatus();
      if (!permission.cameraGranted && !permission.cameraDenied) {
        permission = await bridge.requestPermission();
      }
      if (!permission.cameraGranted) {
        starting = false;
        initialized = true;
        notifyListeners();
        return;
      }

      capabilities = await bridge.getCapabilities();
      final lens =
          capabilities!.defaultBack ?? capabilities!.cameras.firstOrNull;
      if (lens == null) {
        errorMessage = 'No physical camera was detected on this device.';
        starting = false;
        initialized = true;
        notifyListeners();
        return;
      }

      _eventSub ??= bridge.events.listen(_onEvent, onError: (_) {});
      await _checkDeviceStatus();
      await selectLens(lens);
      initialized = true;
      await selectCamera(activeCamera);
    } on PlatformException catch (e) {
      errorMessage = e.message ?? e.code;
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      starting = false;
      notifyListeners();
    }
  }

  Future<void> retryPermission() async {
    permission = await bridge.requestPermission();
    notifyListeners();
    if (permission.cameraGranted) {
      await init();
    }
  }

  Future<void> openSystemSettings() => bridge.openSettings();

  Future<void> _checkDeviceStatus() async {
    try {
      final st = await bridge.getDeviceStatus();
      thermalState = st.thermal;
      lowStorageWarning = st.isStorageLow;
      if (st.isStorageCritical) {
        showBanner('Storage nearly full — free space before shooting.');
      }
    } catch (_) {}
  }

  String _resolvedPreviewQuality() {
    final pref = settingsStore.settings.previewQuality;
    if (pref != 'auto') return pref;
    if (thermalState == 'serious' || thermalState == 'critical') return 'low';
    if (thermalState == 'fair') return 'balanced';
    return 'balanced'; // Optimal 30 FPS target for iPhone SE 2020 & Galaxy S21
  }

  Future<void> selectLens(CameraLensInfo lens) async {
    _cancelZoomUpdates();
    starting = true;
    errorMessage = null;
    preview = null;
    notifyListeners();
    try {
      activeLens = lens;
      manualIso = manualIso.clamp(lens.minIso, lens.maxIso);
      manualExposureNs = manualExposureNs.clamp(
        lens.minExposureNs,
        lens.maxExposureNs,
      );
      exposureBias = exposureBias.clamp(
        lens.exposureBiasMin,
        lens.exposureBiasMax,
      );
      manualKelvin = manualKelvin.clamp(lens.kelvinMin, lens.kelvinMax);
      if (!lens.manualExposure) manualExposure = false;
      if (!lens.manualFocus) manualFocus = false;
      if (!lens.manualWhiteBalance) manualWb = false;
      if (!lens.flash) flashMode = FlashMode.off;
      aeAfLocked = false;
      zoom = 1.0.clamp(zoomMin, zoomMax);
      _confirmedZoom = zoom;

      preview = await bridge.start(
        cameraId: lens.id,
        quality: _resolvedPreviewQuality(),
        highRes: settingsStore.settings.highResCapture &&
            lens.supportsHighResCapture,
      );
      hardwareChecks[lens.id] =
          'Preview session opened; still capture not yet verified';
      _lastUploadedLutKey = null;
      await syncLutToPreview();
      await _applyAllControls();
    } on PlatformException catch (e) {
      errorMessage = e.message ?? e.code;
      hardwareChecks[lens.id] = 'Preview failed: ${e.message ?? e.code}';
    } finally {
      starting = false;
      notifyListeners();
    }
  }

  Future<void> flipCamera() async {
    final caps = capabilities;
    final cur = activeLens;
    if (caps == null || cur == null) return;
    final target = cur.isFront ? caps.defaultBack : caps.defaultFront;
    if (target == null) return;
    _haptic(HapticFeedback.selectionClick);
    await selectLens(target);
  }

  Future<void> pauseSession() async {
    _cancelZoomUpdates();
    try {
      await bridge.stop();
    } catch (_) {}
    preview = null;
    notifyListeners();
  }

  Future<void> resumeSession() async {
    if (!permission.cameraGranted) return;
    final lens = activeLens ?? capabilities?.defaultBack;
    if (lens != null && preview == null && !starting) {
      await selectLens(lens);
    }
  }

  // ------------------------------------------------------------- shooting mode
  Future<void> setShootingMode(ShootingMode m) async {
    if (mode == m) return;
    mode = m;
    _haptic(HapticFeedback.selectionClick);

    // Always reset exposure, EV, focus, white balance and lock when switching
    // modes so PHOTO & FILM run strictly automatic and entering MANUAL starts
    // from a clean slate. Preserve zoom so switching modes never alters framing.
    manualExposure = false;
    exposureBias = 0.0;
    manualFocus = false;
    manualFocusDistance = 0.5;
    manualWb = false;
    manualKelvin = 5500;
    manualTint = 0;
    aeAfLocked = false;
    focusPoint = null;

    if (preview != null) {
      try {
        await bridge.setAeAfLock(false);
      } catch (_) {}
      await _applyAllControls();
    }

    if (m == ShootingMode.photo) {
      // PHOTO mode uses the selected camera's default look cleanly
      await selectFilm(activeCamera.defaultFilm, persistForCamera: false);
    }
    await settingsStore.update((s) => s.copyWith(lastMode: m));
    notifyListeners();
  }

  // --------------------------------------------------- camera & film selection
  Future<void> selectManufacturer(CameraManufacturer manufacturer) async {
    if (activeCamera.manufacturer == manufacturer) return;
    final models = CameraCatalog.forManufacturer(manufacturer);
    if (models.isEmpty) return;
    // Prefer a favourited camera from this manufacturer, otherwise its flagship
    final favs = settingsStore.settings.favoriteCameraIds;
    final preferred =
        models.where((c) => favs.contains(c.id)).firstOrNull ?? models.first;
    await selectCamera(preferred);
  }

  Future<void> selectCamera(CameraProfile camera) async {
    activeCamera = camera;
    _haptic(HapticFeedback.selectionClick);

    final s = settingsStore.settings;
    // In PHOTO mode use camera's default look; in FILM/MANUAL restore last
    // compatible film for this camera (never carrying an incompatible film over).
    final rememberedId = s.lastFilmByCamera[camera.id];
    final targetFilmId =
        (mode != ShootingMode.photo &&
            rememberedId != null &&
            camera.isFilmCompatible(rememberedId))
        ? rememberedId
        : camera.defaultFilmId;
    activeFilm = ProfileCatalog.byId(targetFilmId);

    final frame = (s.autoRecommendedFrame && !_userOverrodeFrame)
        ? FramePreset.recommendedFor(camera, signature: s.defaultSignature)
        : activeRecipe.frame.copyWith(styleLabel: camera.frameStyleLabel);

    activeImportedLutId = null;
    activeRecipe = CaptureConfiguration(
      camera: camera,
      film: activeFilm,
      frame: frame,
      aspect: camera.recommendedAspect,
    ).toRecipe();

    final remembered = s.library['last_${camera.id}'];
    if (remembered is Map) {
      final restored = FilmRecipe.fromJson(
        Map<String, dynamic>.from(remembered),
      );
      if (camera.isFilmCompatible(restored.baseProfileId)) {
        activeRecipe = restored;
        activeFilm = restored.profile;
      }
    }
    await settingsStore.update(
      (cur) => cur.copyWith(
        selectedCameraId: camera.id,
        lastRecipeId: activeRecipe.id,
      ),
    );
    notifyListeners();
    await syncLutToPreview();
  }

  Future<void> selectFilm(
    FilmProfile film, {
    bool persistForCamera = true,
  }) async {
    final safeFilm = activeCamera.isFilmCompatible(film.id)
        ? film
        : activeCamera.defaultFilm;
    activeFilm = safeFilm;
    activeImportedLutId = null;
    _haptic(HapticFeedback.selectionClick);

    activeRecipe = CaptureConfiguration(
      camera: activeCamera,
      film: safeFilm,
      frame: activeRecipe.frame,
      aspect: activeRecipe.aspect,
    ).toRecipe();

    if (persistForCamera) {
      await settingsStore.update((cur) {
        final nextMap = Map<String, String>.from(cur.lastFilmByCamera)
          ..[activeCamera.id] = safeFilm.id;
        return cur.copyWith(
          lastFilmByCamera: nextMap,
          lastRecipeId: activeRecipe.id,
        );
      });
    }
    final recent = recentFilms
      ..remove(safeFilm.id)
      ..insert(0, safeFilm.id);
    await settingsStore.update(
      (s) => s.copyWith(
        library: {...s.library, 'recent': recent.take(20).toList()},
      ),
    );
    await rememberKit();
    notifyListeners();
    await syncLutToPreview();
  }

  Future<void> toggleFavoriteCamera(String cameraId) async {
    _haptic(HapticFeedback.selectionClick);
    await settingsStore.update((cur) {
      final next = List<String>.from(cur.favoriteCameraIds);
      if (next.contains(cameraId)) {
        next.remove(cameraId);
      } else {
        next.add(cameraId);
      }
      return cur.copyWith(favoriteCameraIds: next);
    });
    notifyListeners();
  }

  Future<void> applyFrameOverride(FrameSettings frame) async {
    _userOverrodeFrame = true;
    activeRecipe = activeRecipe.copyWith(
      frame: frame.copyWith(styleLabel: activeCamera.frameStyleLabel),
    );
    notifyListeners();
  }

  Future<void> resetToRecommendedFrame() async {
    _userOverrodeFrame = false;
    final rec = FramePreset.recommendedFor(
      activeCamera,
      signature: settingsStore.settings.defaultSignature,
    );
    activeRecipe = activeRecipe.copyWith(frame: rec);
    notifyListeners();
  }

  // ------------------------------------------------------------- recipe & LUT
  Future<void> selectRecipe(FilmRecipe recipe, {String? importedLutId}) async {
    if (activeCamera.monochromeOnly && !recipe.profile.mono) {
      showBanner('This body requires a monochrome profile.');
      return;
    }
    activeRecipe = recipe;
    activeImportedLutId = importedLutId;
    _haptic(HapticFeedback.selectionClick);
    await settingsStore.update((s) => s.copyWith(lastRecipeId: recipe.id));
    notifyListeners();
    await syncLutToPreview();
  }

  Future<void> updateActiveRecipe(FilmRecipe updated) async {
    if (activeCamera.monochromeOnly && !updated.profile.mono) {
      showBanner('This body requires a monochrome profile.');
      return;
    }
    activeRecipe = updated;
    await rememberKit();
    notifyListeners();
    await syncLutToPreview();
  }

  Future<void> syncLutToPreview() async {
    if (preview == null) return;
    final vig = VignetteParams.fromRecipe(activeRecipe);
    final key =
        '${activeRecipe.colorKey}|$activeImportedLutId|${vig.strength.toStringAsFixed(3)}';
    if (key == _lastUploadedLutKey) return;
    _lastUploadedLutKey = key;
    try {
      final lut = await lutManager.resolveLut(
        activeRecipe,
        importedLutId: activeImportedLutId,
      );
      await bridge.setLut(
        lut: lut,
        vignette: vig.strength,
        vignetteFeather: vig.feather,
        enabled: true,
      );
    } catch (_) {}
  }

  // ----------------------------------------------------------- manual controls
  Future<void> _applyAllControls() async {
    final lens = activeLens;
    if (lens == null || preview == null) return;
    try {
      await bridge.setControls(
        exposureMode: (manualExposure && lens.manualExposure)
            ? 'manual'
            : 'auto',
        iso: (manualExposure && lens.manualExposure) ? manualIso : null,
        exposureNs: (manualExposure && lens.manualExposure)
            ? manualExposureNs
            : null,
        exposureBias: (!manualExposure) ? exposureBias : null,
        focusMode: (manualFocus && lens.manualFocus) ? 'manual' : 'auto',
        focusDistance: (manualFocus && lens.manualFocus)
            ? manualFocusDistance
            : null,
        wbMode: (manualWb && lens.manualWhiteBalance) ? 'manual' : 'auto',
        kelvin: (manualWb && lens.manualWhiteBalance) ? manualKelvin : null,
        tint: (manualWb && lens.manualWhiteBalance) ? manualTint : null,
        zoom: zoom,
      );
    } catch (_) {}
  }

  Future<void> setManualIso(double iso) async {
    if (mode != ShootingMode.manual) return;
    final lens = activeLens;
    if (lens == null || !lens.manualExposure) return;
    manualExposure = true;
    manualIso = iso.clamp(lens.minIso, lens.maxIso);
    notifyListeners();
    await bridge.setControls(
      exposureMode: 'manual',
      iso: manualIso,
      exposureNs: manualExposureNs,
    );
  }

  Future<void> setManualShutterNs(int ns) async {
    if (mode != ShootingMode.manual) return;
    final lens = activeLens;
    if (lens == null || !lens.manualExposure) return;
    manualExposure = true;
    manualExposureNs = ns.clamp(lens.minExposureNs, lens.maxExposureNs);
    notifyListeners();
    await bridge.setControls(
      exposureMode: 'manual',
      iso: manualIso,
      exposureNs: manualExposureNs,
    );
  }

  Future<void> setAutoExposure() async {
    manualExposure = false;
    notifyListeners();
    await bridge.setControls(exposureMode: 'auto', exposureBias: exposureBias);
  }

  Future<void> setExposureBias(double ev) async {
    final lens = activeLens;
    if (lens == null || !lens.supportsEv) return;
    manualExposure = false;
    exposureBias = ev.clamp(lens.exposureBiasMin, lens.exposureBiasMax);
    notifyListeners();
    await bridge.setControls(exposureMode: 'auto', exposureBias: exposureBias);
  }

  Future<void> resetExposureBias() => setExposureBias(0.0);

  Future<void> setCaptureMedia(CaptureMedia next) async {
    if (isRecording) {
      showBanner('Stop recording before switching modes.');
      return;
    }
    if (media == next) return;
    media = next;
    _haptic(HapticFeedback.selectionClick);
    if (next == CaptureMedia.photo && torchOn) {
      torchOn = false;
      try {
        await bridge.setTorch(false);
      } catch (_) {}
    }
    if (next == CaptureMedia.video) {
      await _clampVideoSettingsToActiveLens();
      try {
        await bridge.setVideoStabilization(
          settingsStore.settings.videoStabilization,
        );
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _clampVideoSettingsToActiveLens() async {
    final lens = activeLens;
    if (lens == null || lens.videoModes.isEmpty) return;
    final s = settingsStore.settings;
    final matched = lens.videoModeFor(s.videoResolution);
    if (matched == null) return;
    final nextRes = matched.label;
    final nextFps = matched.fps.contains(s.videoFps)
        ? s.videoFps
        : (matched.fps.contains(30) ? 30 : matched.fps.first);
    final nextStab = lens.videoStabilizationModes.contains(s.videoStabilization)
        ? s.videoStabilization
        : lens.videoStabilizationModes.first;
    final nextCodec = lens.videoCodecs.contains(s.videoCodec)
        ? s.videoCodec
        : lens.videoCodecs.first;
    if (nextRes != s.videoResolution ||
        nextFps != s.videoFps ||
        nextStab != s.videoStabilization ||
        nextCodec != s.videoCodec) {
      await settingsStore.update(
        (cur) => cur.copyWith(
          videoResolution: nextRes,
          videoFps: nextFps,
          videoStabilization: nextStab,
          videoCodec: nextCodec,
        ),
      );
    }
  }

  Future<void> toggleTorch() async {
    final lens = activeLens;
    if (lens == null || !lens.torch) return;
    torchOn = !torchOn;
    _haptic(HapticFeedback.selectionClick);
    notifyListeners();
    try {
      await bridge.setTorch(torchOn);
    } catch (_) {
      torchOn = false;
      notifyListeners();
    }
  }

  Future<void> setVideoResolution(String res) async {
    if (isRecording) return;
    final lens = activeLens;
    final modeCap = lens?.videoModeFor(res);
    if (modeCap == null) return;
    final curFps = settingsStore.settings.videoFps;
    final nextFps = modeCap.fps.contains(curFps)
        ? curFps
        : (modeCap.fps.contains(30) ? 30 : modeCap.fps.first);
    await settingsStore.update(
      (s) => s.copyWith(videoResolution: modeCap.label, videoFps: nextFps),
    );
    notifyListeners();
  }

  Future<void> setVideoFps(int fps) async {
    if (isRecording) return;
    final lens = activeLens;
    final modeCap = lens?.videoModeFor(settingsStore.settings.videoResolution);
    if (modeCap == null || !modeCap.fps.contains(fps)) return;
    await settingsStore.update((s) => s.copyWith(videoFps: fps));
    notifyListeners();
  }

  Future<void> setVideoCodec(String codec) async {
    if (isRecording) return;
    final lens = activeLens;
    if (lens != null && !lens.videoCodecs.contains(codec)) return;
    await settingsStore.update((s) => s.copyWith(videoCodec: codec));
    notifyListeners();
  }

  Future<void> setVideoStabilization(String stab) async {
    if (isRecording) return;
    final lens = activeLens;
    if (lens != null && !lens.videoStabilizationModes.contains(stab)) return;
    await settingsStore.update((s) => s.copyWith(videoStabilization: stab));
    try {
      await bridge.setVideoStabilization(stab);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> toggleVideoAudio() async {
    if (isRecording) return;
    final next = !settingsStore.settings.videoAudioEnabled;
    await settingsStore.update((s) => s.copyWith(videoAudioEnabled: next));
    notifyListeners();
  }

  Future<void> setCreativeVideoOverride(bool on) async {
    await settingsStore.update((s) => s.copyWith(creativeVideoOverride: on));
    notifyListeners();
  }

  Future<void> setHighResCapture(bool on) async {
    if (isRecording) return;
    await settingsStore.update((s) => s.copyWith(highResCapture: on));
    final lens = activeLens;
    if (lens != null && lens.supportsHighResCapture) {
      await selectLens(lens);
      showBanner(
        on
            ? 'High-Res capture active (${lens.maxPhotoWidth}×${lens.maxPhotoHeight})'
            : 'Standard resolution (${lens.standardPhotoWidth}×${lens.standardPhotoHeight})',
      );
    }
    notifyListeners();
  }

  Future<void> snapTo180Shutter() async {
    if (mode != ShootingMode.manual) return;
    final targetNs = (1e9 / (settingsStore.settings.videoFps * 2)).round();
    await setManualShutterNs(targetNs);
  }

  Future<void> toggleVideoRecording() async {
    if (isRecording) {
      await stopVideoRecording();
    } else {
      await startVideoRecording();
    }
  }

  Future<void> startVideoRecording() async {
    if (isRecording) return;
    final lens = activeLens;
    if (lens == null || !lens.supportsVideo) {
      showBanner('Active camera does not report supported video formats.');
      return;
    }
    if (!activeCameraAllowsVideo) {
      showBanner(activeCamera.videoCapabilityNote);
      return;
    }
    try {
      final status = await bridge.getDeviceStatus();
      if (status.isStorageCritical) {
        showBanner('Storage critically low — free space before recording.');
        return;
      }
    } catch (_) {}

    await _clampVideoSettingsToActiveLens();
    final s = settingsStore.settings;
    final modeCap = lens.videoModeFor(s.videoResolution);
    if (modeCap == null) {
      showBanner('No verified video format available on this lens.');
      return;
    }

    var useAudio = s.videoAudioEnabled;
    if (useAudio) {
      try {
        final granted = await bridge.requestAudioPermission();
        if (!granted) {
          useAudio = false;
          showBanner('Microphone permission declined — recording muted.');
        }
      } catch (_) {
        useAudio = false;
      }
    }

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final outDir = Directory('${filmRollStore.rootDir.path}/videos');
    if (!outDir.existsSync()) outDir.createSync(recursive: true);
    final outPath = '${outDir.path}/STILL_$stamp.mp4';

    try {
      await syncLutToPreview();
      await bridge.startVideoRecording(
        outPath: outPath,
        width: modeCap.width,
        height: modeCap.height,
        fps: s.videoFps,
        codec: s.videoCodec,
        audio: useAudio,
        stabilization: s.videoStabilization,
        mirrorFront: s.mirrorFront,
      );
      isRecording = true;
      recordingElapsedSeconds = 0;
      _haptic(HapticFeedback.heavyImpact);
      _recordingTimer?.cancel();
      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        recordingElapsedSeconds++;
        notifyListeners();
      });
      notifyListeners();
    } catch (e) {
      showBanner('Video start failed: $e');
    }
  }

  Future<void> stopVideoRecording() async {
    if (!isRecording) return;
    _recordingTimer?.cancel();
    _recordingTimer = null;
    try {
      final res = await bridge.stopVideoRecording();
      isRecording = false;
      lastVideoResult = res;
      audioLevelDb = -60.0;
      audioPeakDb = -60.0;
      _haptic(HapticFeedback.mediumImpact);

      if (settingsStore.settings.autoSaveToLibrary && res.path.isNotEmpty) {
        try {
          await bridge.saveVideoToLibrary(path: res.path);
        } catch (_) {}
      }
      final sec = (res.durationMs / 1000.0).toStringAsFixed(1);
      final mb = (res.fileSizeBytes / (1024 * 1024)).toStringAsFixed(1);
      showBanner(
        'Saved ${res.width}×${res.height} · ${sec}s · ${mb}MB${res.hasAudio ? "" : " (muted)"}',
      );
      notifyListeners();
    } catch (e) {
      isRecording = false;
      showBanner('Video stop error: $e');
      notifyListeners();
    }
  }

  Future<void> setManualFocus(double distance01) async {
    if (mode != ShootingMode.manual) return;
    final lens = activeLens;
    if (lens == null || !lens.manualFocus) return;
    manualFocus = true;
    manualFocusDistance = distance01.clamp(0.0, 1.0);
    notifyListeners();
    await bridge.setControls(
      focusMode: 'manual',
      focusDistance: manualFocusDistance,
    );
  }

  Future<void> setAutoFocus() async {
    manualFocus = false;
    notifyListeners();
    await bridge.setControls(focusMode: 'auto');
  }

  Future<void> setManualWhiteBalance({double? kelvin, double? tint}) async {
    if (mode != ShootingMode.manual) return;
    final lens = activeLens;
    if (lens == null || !lens.manualWhiteBalance) return;
    manualWb = true;
    if (kelvin != null) {
      manualKelvin = kelvin.clamp(lens.kelvinMin, lens.kelvinMax);
    }
    if (tint != null) {
      manualTint = tint.clamp(-100.0, 100.0);
    }
    notifyListeners();
    await bridge.setControls(
      wbMode: 'manual',
      kelvin: manualKelvin,
      tint: manualTint,
    );
  }

  Future<void> setAutoWhiteBalance() async {
    manualWb = false;
    notifyListeners();
    await bridge.setControls(wbMode: 'auto');
  }

  Future<void> tapFocus(double nx, double ny, {bool lock = false}) async {
    if (preview == null) return;
    manualFocus = false;
    aeAfLocked = lock;
    focusPoint = Offset(nx.clamp(0.0, 1.0), ny.clamp(0.0, 1.0));
    _haptic(lock ? HapticFeedback.mediumImpact : HapticFeedback.lightImpact);
    notifyListeners();
    _focusReticleTimer?.cancel();
    if (!lock) {
      _focusReticleTimer = Timer(const Duration(seconds: 2), () {
        focusPoint = null;
        notifyListeners();
      });
    }
    try {
      await bridge.tapToFocus(x: nx, y: ny, lock: lock);
    } catch (_) {}
  }

  Future<void> toggleAeAfLock() async {
    aeAfLocked = !aeAfLocked;
    _haptic(HapticFeedback.selectionClick);
    notifyListeners();
    try {
      await bridge.setAeAfLock(aeAfLocked);
    } catch (_) {}
  }

  void cycleFlash() {
    if (activeLens?.flash != true) return;
    flashMode = switch (flashMode) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.on,
      FlashMode.on => FlashMode.off,
    };
    _haptic(HapticFeedback.selectionClick);
    notifyListeners();
  }

  void cycleTimer() {
    timerSeconds = switch (timerSeconds) {
      0 => 3,
      3 => 10,
      _ => 0,
    };
    _haptic(HapticFeedback.selectionClick);
    notifyListeners();
  }

  // ------------------------------------------------------------------ capture
  Future<void> triggerShutter() async {
    if (capturing || preview == null) return;

    // Self-timer countdown if set
    if (timerSeconds > 0 && timerCountdown == 0) {
      timerCountdown = timerSeconds;
      notifyListeners();
      _countdownTimer?.cancel();
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        timerCountdown--;
        _haptic(HapticFeedback.lightImpact);
        notifyListeners();
        if (timerCountdown <= 0) {
          t.cancel();
          _executeCapture();
        }
      });
      return;
    }

    await _executeCapture();
  }

  void cancelTimer() {
    _countdownTimer?.cancel();
    timerCountdown = 0;
    notifyListeners();
  }

  Future<void> _executeCapture() async {
    final lens = activeLens;
    if (lens == null) return;
    final st = await bridge.getDeviceStatus();
    if (st.isStorageCritical) {
      showBanner('Not enough storage to save photograph.');
      return;
    }

    if (processingCount >= 2) {
      showBanner('Finishing photographs — please wait.');
      return;
    }
    capturing = true;
    _cancelZoomUpdates();
    notifyListeners();
    _haptic(HapticFeedback.heavyImpact);
    if (settingsStore.settings.shutterSound) {
      bridge.playShutterSound().catchError((_) {});
    }

    final recipeSnapshot = activeRecipe.copyWith(
      captureContext: {
        'maxNativeDimension': lens.maxPhotoWidth > lens.maxPhotoHeight
            ? lens.maxPhotoWidth
            : lens.maxPhotoHeight,
        'hardwareId': lens.id,
        'physicalFocalMm': lens.focalLengthMm,
        'physicalEquivalentMm': lens.focalLength35mm,
        'zoom': zoom,
        'referenceCamera': activeCamera.id,
      },
    );
    final importedLutSnapshot = activeImportedLutId;
    final settingsSnapshot = settingsStore.settings;
    final useHeif = settingsSnapshot.captureFormat == 'heif' && lens.heif;
    final wantRaw = settingsSnapshot.captureRaw;
    final frameNumber = filmRollStore.nextFrameNumber;
    final rollNumber = filmRollStore.currentRollNumber;
    final virtualLimit = settingsSnapshot.virtualRoll.limit;

    try {
      // Commit the final gesture value before taking the photo.
      await bridge.setControls(zoom: zoom);
      final captureDir = Directory(
        '${filmRollStore.photosDir.path}/still_${DateTime.now().millisecondsSinceEpoch}',
      );
      await captureDir.create(recursive: true);

      final nativeRes = await bridge.capture(
        dir: captureDir.path,
        format: useHeif ? 'heif' : 'jpeg',
        raw: wantRaw,
        flash: flashMode.name,
        mirrorFront: settingsSnapshot.mirrorFront,
        quality: 0.96,
      );

      hardwareChecks[lens.id] =
          'Native still captured: ${nativeRes.width}×${nativeRes.height}';
      lastCaptureHardwareId = lens.id;
      if (nativeRes.rawFallbackReason != null && wantRaw) {
        showBanner('RAW unavailable: ${nativeRes.rawFallbackReason}');
      }

      // Queue background processing so the user can keep shooting immediately.
      processingCount++;
      notifyListeners();

      _processingQueue = _processingQueue.then((_) async {
        try {
          await _processCapturedPhoto(
            captureDir: captureDir,
            nativeRes: nativeRes,
            recipe: recipeSnapshot,
            importedLutId: importedLutSnapshot,
            settings: settingsSnapshot,
            frameNumber: frameNumber,
            rollNumber: rollNumber,
            virtualLimit: virtualLimit,
          );
        } catch (e) {
          showBanner('Processing failed: $e');
        } finally {
          processingCount = (processingCount - 1).clamp(0, 999);
          notifyListeners();
        }
      });
    } on PlatformException catch (e) {
      showBanner('Capture failed: ${e.message ?? e.code}');
    } catch (e) {
      showBanner('Capture failed: $e');
    } finally {
      capturing = false;
      notifyListeners();
    }
  }

  Future<void> _processCapturedPhoto({
    required Directory captureDir,
    required NativeCaptureResult nativeRes,
    required FilmRecipe recipe,
    required String? importedLutId,
    required AppSettings settings,
    required int frameNumber,
    required int rollNumber,
    required int? virtualLimit,
  }) async {
    final captureZoom =
        (recipe.captureContext['zoom'] as num?)?.toDouble() ?? 1;
    final dimension = (nativeRes.width > nativeRes.height
        ? nativeRes.width
        : nativeRes.height);
    final decoded = await bridge.decodeUpright(
      path: nativeRes.originalPath,
      maxDimension: captureZoom > 1
          ? (dimension / captureZoom).floor().clamp(1, dimension)
          : null,
    );
    final rawFile = File(decoded.rawPath);
    try {
      final rgba = await rawFile.readAsBytes();
      final lut = await lutManager.resolveLut(
        recipe,
        importedLutId: importedLutId,
      );
      final crop = recipe.aspect.cropRect(decoded.width, decoded.height);
      final qualityScale = (thermalState == 'critical')
          ? 0.4
          : (thermalState == 'serious' ? 0.8 : 1.0);

      final job = PixelJob.build(
        rgba: rgba,
        width: decoded.width,
        height: decoded.height,
        crop: crop,
        lut: lut,
        recipe: recipe,
        seed: nativeRes.meta.dateTime.millisecondsSinceEpoch & 0x7FFFFFFF,
        qualityScale: qualityScale,
      );

      // Run heavy full-resolution pixel pipeline in a background isolate.
      final processedRgba = await Isolate.run(() => runPixelJob(job));

      final ext = nativeRes.format == 'heif' ? 'heic' : 'jpg';
      final mime = nativeRes.format == 'heif' ? 'image/heif' : 'image/jpeg';
      final unframedPath = '${captureDir.path}/processed.$ext';
      final softwareTag = 'STILL. · ${recipe.name}';

      // Apply default signature if frame signature is blank
      final effectiveFrame = recipe.frame.signature.isEmpty
          ? recipe.frame.copyWith(signature: settings.defaultSignature)
          : recipe.frame;

      String finalProcessedPath = unframedPath;
      String? framedPath;
      int finalW = crop.w;
      int finalH = crop.h;

      if (effectiveFrame.isClean) {
        await _encodeBuffer(
          rgba: processedRgba,
          width: crop.w,
          height: crop.h,
          format: nativeRes.format,
          exifSourcePath: nativeRes.originalPath,
          outPath: unframedPath,
          software: softwareTag,
        );
      } else {
        // Render full-resolution frame (never cropping the photo)
        final framed = await FrameRenderer.renderFullRes(
          rgba: processedRgba,
          width: crop.w,
          height: crop.h,
          settings: effectiveFrame,
          metadata: nativeRes.meta,
          recipeName: recipe.name,
          frameNumber: frameNumber,
        );
        finalW = framed.width;
        finalH = framed.height;

        if (settings.saveBothFramedAndUnframed) {
          await _encodeBuffer(
            rgba: processedRgba,
            width: crop.w,
            height: crop.h,
            format: nativeRes.format,
            exifSourcePath: nativeRes.originalPath,
            outPath: unframedPath,
            software: softwareTag,
          );
          framedPath = '${captureDir.path}/framed.$ext';
          await _encodeBuffer(
            rgba: framed.rgba,
            width: framed.width,
            height: framed.height,
            format: nativeRes.format,
            exifSourcePath: nativeRes.originalPath,
            outPath: framedPath,
            software: softwareTag,
          );
        } else {
          await _encodeBuffer(
            rgba: framed.rgba,
            width: framed.width,
            height: framed.height,
            format: nativeRes.format,
            exifSourcePath: nativeRes.originalPath,
            outPath: unframedPath,
            software: softwareTag,
          );
        }
      }

      // Build lightweight thumbnail (max 420px) for fast Film Roll scrolling
      final thumbPath =
          '${filmRollStore.thumbsDir.path}/${captureDir.uri.pathSegments.where((s) => s.isNotEmpty).last}.jpg';
      await _generateThumbnail(
        sourcePath: framedPath ?? finalProcessedPath,
        outPath: thumbPath,
      );

      // Save to system photo library if enabled
      if (settings.autoSaveToLibrary) {
        if (framedPath != null && settings.saveBothFramedAndUnframed) {
          await bridge.saveToLibrary(
            path: unframedPath,
            mime: mime,
            rawDngPath: nativeRes.rawPath,
          );
          await bridge.saveToLibrary(path: framedPath, mime: mime);
        } else {
          await bridge.saveToLibrary(
            path: framedPath ?? finalProcessedPath,
            mime: mime,
            rawDngPath: nativeRes.rawPath,
          );
        }
      }

      final entry = FilmPhotoEntry(
        id: 'photo_${DateTime.now().microsecondsSinceEpoch}',
        capturedAt: nativeRes.meta.dateTime,
        metadata: nativeRes.meta,
        recipe: recipe,
        frameSettings: effectiveFrame,
        originalPath: nativeRes.originalPath,
        processedPath: finalProcessedPath,
        framedPath: framedPath,
        rawPath: nativeRes.rawPath,
        thumbnailPath: thumbPath,
        rawFallbackReason: nativeRes.rawFallbackReason,
        width: finalW,
        height: finalH,
        frameNumber: frameNumber,
        rollNumber: rollNumber,
      );

      await filmRollStore.addEntry(entry, virtualRollLimit: virtualLimit);

      if (!settings.retainOriginal) {
        final orig = File(nativeRes.originalPath);
        if (await orig.exists()) {
          // Keep original only if user opted into retaining originals
          await orig.delete().catchError((_) => orig);
        }
      }
    } finally {
      if (await rawFile.exists()) {
        await rawFile.delete().catchError((_) => rawFile);
      }
    }
  }

  /// Non-destructively reprocesses an existing Film Roll entry from its
  /// retained full-resolution original with a new [recipe] and/or [frame].
  Future<FilmPhotoEntry> reprocessEntry(
    FilmPhotoEntry entry, {
    FilmRecipe? newRecipe,
    FrameSettings? newFrame,
  }) async {
    if (!entry.hasOriginal) {
      throw StateError('Original file is not retained for this photograph.');
    }
    final recipe = (newRecipe ?? entry.recipe).copyWith(
      captureContext: entry.recipe.captureContext,
    );
    final frame = newFrame ?? entry.frameSettings;
    final captureZoom =
        (recipe.captureContext['zoom'] as num?)?.toDouble() ?? 1;
    final nativeDimension =
        (recipe.captureContext['maxNativeDimension'] as num?)?.toInt();
    final decoded = await bridge.decodeUpright(
      path: entry.originalPath,
      maxDimension: captureZoom > 1 && nativeDimension != null
          ? (nativeDimension / captureZoom).floor().clamp(1, nativeDimension)
          : null,
    );
    final rawFile = File(decoded.rawPath);
    try {
      final rgba = await rawFile.readAsBytes();
      final lut = await lutManager.resolveLut(recipe);
      final crop = recipe.aspect.cropRect(decoded.width, decoded.height);
      final job = PixelJob.build(
        rgba: rgba,
        width: decoded.width,
        height: decoded.height,
        crop: crop,
        lut: lut,
        recipe: recipe,
        seed: entry.capturedAt.millisecondsSinceEpoch & 0x7FFFFFFF,
      );
      final processedRgba = await Isolate.run(() => runPixelJob(job));

      final parentDir = File(entry.processedPath).parent.path;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final outPath = '$parentDir/reprocessed_$stamp.jpg';
      final softwareTag = 'STILL. · ${recipe.name}';

      int finalW = crop.w;
      int finalH = crop.h;

      if (frame.isClean) {
        await _encodeBuffer(
          rgba: processedRgba,
          width: crop.w,
          height: crop.h,
          format: 'jpeg',
          exifSourcePath: entry.originalPath,
          outPath: outPath,
          software: softwareTag,
        );
      } else {
        final framed = await FrameRenderer.renderFullRes(
          rgba: processedRgba,
          width: crop.w,
          height: crop.h,
          settings: frame,
          metadata: entry.metadata,
          recipeName: recipe.name,
          frameNumber: entry.frameNumber,
        );
        finalW = framed.width;
        finalH = framed.height;
        await _encodeBuffer(
          rgba: framed.rgba,
          width: framed.width,
          height: framed.height,
          format: 'jpeg',
          exifSourcePath: entry.originalPath,
          outPath: outPath,
          software: softwareTag,
        );
      }

      final thumbPath = '${filmRollStore.thumbsDir.path}/thumb_$stamp.jpg';
      await _generateThumbnail(sourcePath: outPath, outPath: thumbPath);

      final updated = entry.copyWith(
        recipe: recipe,
        frameSettings: frame,
        processedPath: outPath,
        framedPath: null,
        thumbnailPath: thumbPath,
        width: finalW,
        height: finalH,
      );
      await filmRollStore.updateEntry(updated);
      return updated;
    } finally {
      if (await rawFile.exists()) {
        await rawFile.delete().catchError((_) => rawFile);
      }
    }
  }

  Future<void> _encodeBuffer({
    required Uint8List rgba,
    required int width,
    required int height,
    required String format,
    required String exifSourcePath,
    required String outPath,
    required String software,
  }) async {
    final tmpRaw = File('${outPath}_tmp.rgba');
    await tmpRaw.writeAsBytes(rgba, flush: true);
    try {
      await bridge.encodeImage(
        rawPath: tmpRaw.path,
        width: width,
        height: height,
        format: format,
        quality: 0.94,
        exifSourcePath: exifSourcePath,
        outPath: outPath,
        software: software,
      );
    } finally {
      if (await tmpRaw.exists()) {
        await tmpRaw.delete().catchError((_) => tmpRaw);
      }
    }
  }

  Future<void> _generateThumbnail({
    required String sourcePath,
    required String outPath,
  }) async {
    try {
      final dec = await bridge.decodeUpright(
        path: sourcePath,
        maxDimension: 420,
      );
      try {
        await bridge.encodeImage(
          rawPath: dec.rawPath,
          width: dec.width,
          height: dec.height,
          format: 'jpeg',
          quality: 0.82,
          outPath: outPath,
          software: 'STILL.',
        );
      } finally {
        final f = File(dec.rawPath);
        if (await f.exists()) await f.delete().catchError((_) => f);
      }
    } catch (_) {}
  }

  // ------------------------------------------------------------------ events
  void _onEvent(CameraEvent event) {
    switch (event) {
      case ExposureTelemetryEvent():
        telemetry = event;
        notifyListeners();
      case LevelEvent():
        level = event;
        notifyListeners();
      case OrientationEvent():
        if (uiRotationDegrees != event.degrees) {
          uiRotationDegrees = event.degrees;
          notifyListeners();
        }
      case FocusStateEvent():
        final prev = focusState;
        focusState = event.state;
        if (prev != 'focused' && event.state == 'focused') {
          _haptic(HapticFeedback.selectionClick);
        }
        notifyListeners();
      case ThermalStateEvent():
        thermalState = event.state;
        if (thermalState == 'serious' || thermalState == 'critical') {
          showBanner('Device warm — adaptive preview quality active.');
        }
        notifyListeners();
      case AudioLevelEvent():
        audioLevelDb = event.db;
        audioPeakDb = event.peakDb;
        notifyListeners();
      case VideoStatusEvent():
        if (event.state == 'interrupted' && isRecording) {
          stopVideoRecording();
        }
        notifyListeners();
      case SessionStateEvent():
        if (event.state == 'interrupted') {
          showBanner('Camera paused by system.');
        } else if (event.state == 'error' && event.message != null) {
          errorMessage = event.message;
        }
        notifyListeners();
      case AnalysisFrameEvent():
        if (activeLens != null &&
            hardwareChecks[activeLens!.id]?.startsWith(
                  'Preview session opened',
                ) ==
                true) {
          hardwareChecks[activeLens!.id] =
              'Preview frames received; still capture not yet verified';
        }
        final s = settingsStore.settings;
        if (s.showHistogram || s.showZebra || s.showFocusPeaking) {
          analysis = FrameAnalyzer.analyze(
            luma: event.luma,
            width: event.width,
            height: event.height,
            computeZebra: s.showZebra,
            computePeaking: s.showFocusPeaking,
          );
          notifyListeners();
        }
    }
  }

  void showBanner(String message) {
    statusBanner = message;
    notifyListeners();
    _bannerTimer?.cancel();
    _bannerTimer = Timer(const Duration(seconds: 3), () {
      statusBanner = null;
      notifyListeners();
    });
  }

  void _haptic(Future<void> Function() fn) {
    if (settingsStore.settings.haptics) {
      fn();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelZoomUpdates();
    _eventSub?.cancel();
    _focusReticleTimer?.cancel();
    _bannerTimer?.cancel();
    _countdownTimer?.cancel();
    _recordingTimer?.cancel();
    bridge.stop().catchError((_) {});
    super.dispose();
  }
}
