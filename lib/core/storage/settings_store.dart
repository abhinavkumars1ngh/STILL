import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

enum GridOverlay { none, thirds, golden, crosshair }

enum ShootingMode { auto, film, manual }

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
  final String captureFormat; // 'jpeg' | 'heif'
  final bool captureRaw;
  final bool retainOriginal;
  final bool saveBothFramedAndUnframed;
  final bool autoSaveToLibrary;
  final bool shutterSound;
  final bool haptics;
  final bool mirrorFront;
  final String previewQuality; // 'auto' | 'high' | 'balanced' | 'low'
  final GridOverlay grid;
  final bool showLevel;
  final bool showHistogram;
  final bool showZebra;
  final bool showFocusPeaking;
  final VirtualRollMode virtualRoll;
  final String defaultSignature;
  final ShootingMode lastMode;
  final String lastRecipeId;

  const AppSettings({
    this.captureFormat = 'jpeg',
    this.captureRaw = false,
    this.retainOriginal = true,
    this.saveBothFramedAndUnframed = false,
    this.autoSaveToLibrary = true,
    this.shutterSound = true,
    this.haptics = true,
    this.mirrorFront = true,
    this.previewQuality = 'auto',
    this.grid = GridOverlay.thirds,
    this.showLevel = true,
    this.showHistogram = false,
    this.showZebra = false,
    this.showFocusPeaking = false,
    this.virtualRoll = VirtualRollMode.off,
    this.defaultSignature = 'STILL.',
    this.lastMode = ShootingMode.film,
    this.lastRecipeId = 'builtin_jp_nostalgia_negative',
  });

  AppSettings copyWith({
    String? captureFormat,
    bool? captureRaw,
    bool? retainOriginal,
    bool? saveBothFramedAndUnframed,
    bool? autoSaveToLibrary,
    bool? shutterSound,
    bool? haptics,
    bool? mirrorFront,
    String? previewQuality,
    GridOverlay? grid,
    bool? showLevel,
    bool? showHistogram,
    bool? showZebra,
    bool? showFocusPeaking,
    VirtualRollMode? virtualRoll,
    String? defaultSignature,
    ShootingMode? lastMode,
    String? lastRecipeId,
  }) =>
      AppSettings(
        captureFormat: captureFormat ?? this.captureFormat,
        captureRaw: captureRaw ?? this.captureRaw,
        retainOriginal: retainOriginal ?? this.retainOriginal,
        saveBothFramedAndUnframed:
            saveBothFramedAndUnframed ?? this.saveBothFramedAndUnframed,
        autoSaveToLibrary: autoSaveToLibrary ?? this.autoSaveToLibrary,
        shutterSound: shutterSound ?? this.shutterSound,
        haptics: haptics ?? this.haptics,
        mirrorFront: mirrorFront ?? this.mirrorFront,
        previewQuality: previewQuality ?? this.previewQuality,
        grid: grid ?? this.grid,
        showLevel: showLevel ?? this.showLevel,
        showHistogram: showHistogram ?? this.showHistogram,
        showZebra: showZebra ?? this.showZebra,
        showFocusPeaking: showFocusPeaking ?? this.showFocusPeaking,
        virtualRoll: virtualRoll ?? this.virtualRoll,
        defaultSignature: defaultSignature ?? this.defaultSignature,
        lastMode: lastMode ?? this.lastMode,
        lastRecipeId: lastRecipeId ?? this.lastRecipeId,
      );

  Map<String, dynamic> toJson() => {
        'captureFormat': captureFormat,
        'captureRaw': captureRaw,
        'retainOriginal': retainOriginal,
        'saveBothFramedAndUnframed': saveBothFramedAndUnframed,
        'autoSaveToLibrary': autoSaveToLibrary,
        'shutterSound': shutterSound,
        'haptics': haptics,
        'mirrorFront': mirrorFront,
        'previewQuality': previewQuality,
        'grid': grid.name,
        'showLevel': showLevel,
        'showHistogram': showHistogram,
        'showZebra': showZebra,
        'showFocusPeaking': showFocusPeaking,
        'virtualRoll': virtualRoll.name,
        'defaultSignature': defaultSignature,
        'lastMode': lastMode.name,
        'lastRecipeId': lastRecipeId,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) {
    const d = AppSettings();
    return AppSettings(
      captureFormat: (j['captureFormat'] as String?) ?? d.captureFormat,
      captureRaw: j['captureRaw'] as bool? ?? d.captureRaw,
      retainOriginal: j['retainOriginal'] as bool? ?? d.retainOriginal,
      saveBothFramedAndUnframed:
          j['saveBothFramedAndUnframed'] as bool? ?? d.saveBothFramedAndUnframed,
      autoSaveToLibrary: j['autoSaveToLibrary'] as bool? ?? d.autoSaveToLibrary,
      shutterSound: j['shutterSound'] as bool? ?? d.shutterSound,
      haptics: j['haptics'] as bool? ?? d.haptics,
      mirrorFront: j['mirrorFront'] as bool? ?? d.mirrorFront,
      previewQuality: (j['previewQuality'] as String?) ?? d.previewQuality,
      grid: GridOverlay.values
          .firstWhere((g) => g.name == j['grid'], orElse: () => d.grid),
      showLevel: j['showLevel'] as bool? ?? d.showLevel,
      showHistogram: j['showHistogram'] as bool? ?? d.showHistogram,
      showZebra: j['showZebra'] as bool? ?? d.showZebra,
      showFocusPeaking: j['showFocusPeaking'] as bool? ?? d.showFocusPeaking,
      virtualRoll: VirtualRollMode.values.firstWhere(
          (v) => v.name == j['virtualRoll'],
          orElse: () => d.virtualRoll),
      defaultSignature: (j['defaultSignature'] as String?) ?? d.defaultSignature,
      lastMode: ShootingMode.values
          .firstWhere((m) => m.name == j['lastMode'], orElse: () => d.lastMode),
      lastRecipeId: (j['lastRecipeId'] as String?) ?? d.lastRecipeId,
    );
  }
}

class SettingsStore extends ChangeNotifier {
  final Directory rootDir;
  AppSettings _settings = const AppSettings();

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

  Future<void> update(AppSettings Function(AppSettings current) transform) async {
    _settings = transform(_settings);
    notifyListeners();
    await _file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(_settings.toJson()));
  }
}
