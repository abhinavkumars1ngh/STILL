import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/camera/capture_controller.dart';
import '../../core/camera/viewfinder_geometry.dart';
import '../../core/camera_profiles/camera_manufacturer.dart';
import '../../core/frame/frame_settings.dart';
import '../../core/metadata/capture_metadata.dart';
import '../../core/storage/settings_store.dart';
import '../theme/still_theme.dart';
import '../widgets/camera_zoom_controls.dart';
import '../widgets/contextual_tools_tray.dart';
import '../widgets/manual_controls_panel.dart';
import '../widgets/viewfinder_overlays.dart';
import 'camera_kits_screen.dart';
import 'camera_library_screen.dart';
import 'film_picker_sheet.dart';
import 'film_roll_screen.dart';
import 'frame_studio_screen.dart';
import 'recipe_studio_screen.dart';
import 'settings_screen.dart';

/// Primary STILL. camera screen — true WYSIWYG viewfinder, minimalist
/// reference layout, and expandable Full Viewfinder mode.
class CameraScreen extends StatefulWidget {
  final CameraController controller;
  const CameraScreen({super.key, required this.controller});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  bool _manualControlsExpanded = true;
  bool _fullViewfinder = false;
  bool _showFilmEvSlider = false;
  bool _showFramePreview = false;
  String? _selectedProControl;
  double _pinchStartZoom = 1.0;
  bool _showPinchZoomBadge = false;
  Timer? _pinchBadgeTimer;

  CameraController get c => widget.controller;

  @override
  void dispose() {
    _pinchBadgeTimer?.cancel();
    super.dispose();
  }

  void _triggerPinchBadge() {
    if (!_showPinchZoomBadge) setState(() => _showPinchZoomBadge = true);
    _pinchBadgeTimer?.cancel();
    _pinchBadgeTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _showPinchZoomBadge = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        c,
        c.settingsStore,
        c.recipeStore,
        c.filmRollStore,
      ]),
      builder: (context, _) {
        if (c.initialized && !c.permission.cameraGranted) {
          return _buildPermissionView();
        }
        final compact = MediaQuery.of(context).size.height < 700;

        return Scaffold(
          backgroundColor: StillColors.matteBlack,
          body: SafeArea(
            child: _fullViewfinder
                ? _buildFullViewfinderBody(compact: compact)
                : _buildStandardBody(compact: compact),
          ),
        );
      },
    );
  }

  // ----------------------------------------------------------- STANDARD BODY
  // Calm 4-region hierarchy:
  //   1. Minimal top toolbar (+ Pro-only telemetry strip)
  //   2. Dominant, immersive live viewfinder
  //   3. Contextual controls (zoom/EV, single Camera·Film pill, collapsible Pro strip)
  //   4. Balanced bottom capture dock
  Widget _buildStandardBody({required bool compact}) {
    final isPro = c.mode == ShootingMode.manual;
    return Column(
      children: [
        // 1. Minimal top toolbar
        _buildTopBar(),
        AnimatedSize(
          duration: StillMotion.normal,
          curve: StillMotion.curve,
          child: isPro ? _buildTelemetryStrip() : const SizedBox.shrink(),
        ),

        // 2. Dominant live viewfinder
        Expanded(child: _buildViewfinderArea(compact: compact)),

        // 3. Contextual controls
        SizedBox(height: compact ? 6 : 8),
        _buildZoomStrip(),
        AnimatedSize(
          duration: StillMotion.normal,
          curve: StillMotion.curve,
          child: (_showFilmEvSlider && !isPro)
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _buildFilmEvBar(),
                )
              : const SizedBox.shrink(),
        ),
        SizedBox(height: compact ? 6 : 8),
        _buildCameraAndFilmSelectorLine(),
        AnimatedSize(
          duration: StillMotion.normal,
          curve: StillMotion.curve,
          child: (isPro && _manualControlsExpanded)
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: ManualControlsPanel(
                    controller: c,
                    initialControl: _selectedProControl,
                  ),
                )
              : const SizedBox.shrink(),
        ),
        AnimatedSize(
          duration: StillMotion.normal,
          curve: StillMotion.curve,
          child: (c.isVideoMode && !c.activeCameraAllowsVideo)
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _buildStillsOnlyVideoBanner(),
                )
              : const SizedBox.shrink(),
        ),

        // 4. Balanced bottom capture dock
        SizedBox(height: compact ? 8 : 12),
        _buildModeBar(),
        SizedBox(height: compact ? 8 : 12),
        _buildShutterDeck(compact: compact),
        SizedBox(height: compact ? 6 : 10),
      ],
    );
  }

  // --------------------------------------------------- FULL VIEWFINDER BODY
  Widget _buildFullViewfinderBody({required bool compact}) {
    return Column(
      children: [
        // Minimal floating header: active style pill + 1-tap collapse button
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
          child: Row(
            children: [
              GestureDetector(
                onTap: _openCameraLibraryPopup,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: StillColors.graphite.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: StillColors.graphiteLight,
                      width: 0.7,
                    ),
                  ),
                  child: Text(
                    c.mode == ShootingMode.photo
                        ? c.activeCamera.shortModelName
                        : '${c.activeCamera.shortModelName} · ${c.activeFilm.name}',
                    style: StillText.monoSmall.copyWith(
                      color: StillColors.ivory,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (c.mode != ShootingMode.photo)
                GestureDetector(
                  onTap: _openFilmPickerPopup,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: StillColors.graphite.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: StillColors.graphiteLight,
                        width: 0.7,
                      ),
                    ),
                    child: Text(
                      'FILM',
                      style: StillText.monoSmall.copyWith(
                        color: StillColors.amber,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              IconButton(
                tooltip: 'Quick Controls',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.tune,
                  size: 19,
                  color: StillColors.mutedSilver,
                ),
                onPressed: _openFullViewfinderQuickSheet,
              ),
              IconButton(
                tooltip: 'Exit Full Viewfinder',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.fullscreen_exit,
                  size: 21,
                  color: StillColors.amber,
                ),
                onPressed: () => setState(() => _fullViewfinder = false),
              ),
            ],
          ),
        ),
        Expanded(child: _buildViewfinderArea(compact: compact)),
        const SizedBox(height: 6),
        _buildZoomStrip(),
        const SizedBox(height: 8),
        _buildShutterDeck(compact: compact),
        const SizedBox(height: 10),
      ],
    );
  }

  // --------------------------------------------------------------- TOP BAR
  Widget _buildTopBar() {
    final lens = c.activeLens;
    final flashIcon = switch (c.flashMode) {
      FlashMode.off => Icons.flash_off,
      FlashMode.auto => Icons.flash_auto,
      FlashMode.on => Icons.flash_on,
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 2),
      child: Row(
        children: [
          const Text('STILL.', style: StillText.brand),
          if (c.settingsStore.settings.virtualRoll.limit != null) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: StillColors.graphite,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '${c.filmRollStore.currentRollExposures}/${c.settingsStore.settings.virtualRoll.limit}',
                style: StillText.monoSmall.copyWith(
                  color: StillColors.amber,
                  fontSize: 10,
                ),
              ),
            ),
          ],
          const Spacer(),
          if (c.isVideoMode) ...[
            if (lens?.torch == true)
              IconButton(
                tooltip: c.torchOn ? 'Torch On' : 'Torch Off',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  c.torchOn ? Icons.flashlight_on : Icons.flashlight_off,
                  size: 19,
                  color: c.torchOn ? StillColors.amber : StillColors.mutedSilver,
                ),
                onPressed: c.toggleTorch,
              ),
            IconButton(
              tooltip: c.settingsStore.settings.videoAudioEnabled
                  ? 'Audio On'
                  : 'Audio Muted',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                c.settingsStore.settings.videoAudioEnabled
                    ? Icons.mic_none
                    : Icons.mic_off_outlined,
                size: 19,
                color: c.settingsStore.settings.videoAudioEnabled
                    ? StillColors.ivory
                    : StillColors.mutedSilver,
              ),
              onPressed: c.isRecording ? null : c.toggleVideoAudio,
            ),
            if (lens != null && lens.videoModes.isNotEmpty)
              GestureDetector(
                onTap: c.isRecording ? null : _cycleQuickVideoFormat,
                child: Container(
                  margin: const EdgeInsets.only(right: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: StillColors.graphite,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: StillColors.graphiteLight,
                      width: 0.7,
                    ),
                  ),
                  child: Text(
                    '${c.settingsStore.settings.videoResolution}·${c.settingsStore.settings.videoFps}',
                    style: StillText.monoSmall.copyWith(
                      color: StillColors.amber,
                      fontSize: 10,
                    ),
                  ),
                ),
              ),
          ] else if (lens?.flash == true)
            IconButton(
              tooltip: 'Flash',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                flashIcon,
                size: 19,
                color: c.flashMode == FlashMode.off
                    ? StillColors.mutedSilver
                    : StillColors.amber,
              ),
              onPressed: c.cycleFlash,
            ),
          if (!c.isVideoMode)
            IconButton(
              tooltip: _showFramePreview
                  ? 'Clean Viewfinder'
                  : 'Preview Film Frame',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                _showFramePreview
                    ? Icons.filter_frames
                    : Icons.filter_frames_outlined,
                size: 19,
                color: _showFramePreview
                    ? StillColors.amber
                    : StillColors.mutedSilver,
              ),
              onPressed: () =>
                  setState(() => _showFramePreview = !_showFramePreview),
            ),
          IconButton(
            tooltip: 'Camera Tools',
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.tune,
              size: 19,
              color: StillColors.ivory,
            ),
            onPressed: _openContextualToolsTray,
          ),
          IconButton(
            tooltip: 'Settings',
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.settings_outlined,
              size: 20,
              color: StillColors.ivory,
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => SettingsScreen(controller: c)),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------- TELEMETRY STRIP
  Widget _buildTelemetryStrip() {
    final s = c.settingsStore.settings;
    final lens = c.activeLens;
    final isoVal = c.manualExposure ? c.manualIso : c.telemetry.iso;
    final ssVal = c.manualExposure
        ? (c.manualExposureNs / 1e9)
        : c.telemetry.exposureSeconds;
    final kelvinVal = c.manualWb ? c.manualKelvin : c.telemetry.kelvin;

    final isoText = c.manualExposure
        ? 'ISO ${c.manualIso.round()}'
        : (isoVal != null ? 'ISO ${isoVal.round()}' : 'ISO AUTO');
    final ssText = MetaFormat.shutterShort(ssVal);
    final wbText = kelvinVal != null ? '${kelvinVal.round()}K' : 'AWB';
    final fmtText = (s.captureRaw && lens?.raw == true)
        ? (s.captureFormat == 'heif' && lens?.heif == true ? 'RAW+H' : 'RAW+J')
        : (s.captureFormat == 'heif' && lens?.heif == true ? 'HEIF' : 'JPEG');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          GestureDetector(
            onTap: () => setState(() {
              _manualControlsExpanded = true;
              _selectedProControl = 'iso';
            }),
            child: Text(
              isoText,
              style: StillText.telemetry.copyWith(
                fontSize: 11.5,
                color: c.manualExposure ? StillColors.amber : StillColors.ivory,
              ),
            ),
          ),
          GestureDetector(
            onTap: () => setState(() {
              _manualControlsExpanded = true;
              _selectedProControl = 'shutter';
            }),
            child: Text(
              ssText,
              style: StillText.telemetry.copyWith(
                fontSize: 11.5,
                color: c.manualExposure ? StillColors.amber : StillColors.ivory,
              ),
            ),
          ),
          GestureDetector(
            onTap: () => setState(() {
              _manualControlsExpanded = true;
              _selectedProControl = 'wb';
            }),
            child: Text(
              wbText,
              style: StillText.telemetry.copyWith(
                fontSize: 11.5,
                color: c.manualWb ? StillColors.amber : StillColors.ivory,
              ),
            ),
          ),
          GestureDetector(
            onTap: () => setState(() {
              _manualControlsExpanded = true;
              _selectedProControl = c.isVideoMode ? 'video' : 'tools';
            }),
            child: Text(
              c.isVideoMode
                  ? '${s.videoResolution}·${s.videoFps}'
                  : fmtText,
              style: StillText.telemetry.copyWith(
                fontSize: 11.5,
                color: (s.captureRaw && lens?.raw == true) || c.isVideoMode
                    ? StillColors.amber
                    : StillColors.mutedSilver,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------ TRUE WYSIWYG VIEWFINDER
  Widget _buildViewfinderArea({required bool compact}) {
    final s = c.settingsStore.settings;
    final recipe = c.activeRecipe;
    final preview = c.preview;
    final lens = c.activeLens;
    final showStamp =
        recipe.frame.style == FrameStyle.analogueDateBack ||
        recipe.frame.stamp.enabled;
    final hasBorderCard =
        _showFramePreview &&
        !c.isVideoMode &&
        recipe.frame.style != FrameStyle.clean &&
        recipe.frame.style != FrameStyle.analogueDateBack;
    final sensorW = preview?.width ?? 3;
    final sensorH = preview?.height ?? 4;

    final liveMeta = CaptureMetadata(
      iso: c.manualExposure ? c.manualIso : c.telemetry.iso,
      exposureSeconds: c.manualExposure
          ? (c.manualExposureNs / 1e9)
          : c.telemetry.exposureSeconds,
      focalLengthMm: lens?.focalLengthMm,
      focalLength35mm: lens?.focalLength35mm,
      aperture: lens?.aperture ?? c.telemetry.aperture,
      dateTime: DateTime.now(),
    );

    // Estimate the attached footer height so the sensor preview + footer fit
    // cleanly together with zero silent cropping of the sensor preview.
    final cardReserve = hasBorderCard ? (compact ? 50.0 : 56.0) : 0.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: LayoutBuilder(
        builder: (ctx, outer) {
          final availPhotoH = (outer.maxHeight - cardReserve).clamp(
            80.0,
            outer.maxHeight,
          );
          final geom = ViewfinderGeometry.compute(
            containerSize: Size(outer.maxWidth, availPhotoH),
            sensorWidth: sensorW,
            sensorHeight: sensorH,
            aspect: recipe.aspect,
          );
          final frameW = geom.sensorRect.width > 0
              ? geom.sensorRect.width
              : outer.maxWidth;
          final frameH = geom.sensorRect.height > 0
              ? geom.sensorRect.height
              : availPhotoH;
          final localCrop = Rect.fromLTWH(
            geom.normalizedCrop.left * frameW,
            geom.normalizedCrop.top * frameH,
            geom.normalizedCrop.width * frameW,
            geom.normalizedCrop.height * frameH,
          );

          return Center(
            child: SizedBox(
              width: frameW,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: frameW,
                    height: frameH,
                    child: ClipRRect(
                      borderRadius: BorderRadius.vertical(
                        top: const Radius.circular(6),
                        bottom: Radius.circular(hasBorderCard ? 0 : 6),
                      ),
                      child: GestureDetector(
                        onScaleStart: (_) => _pinchStartZoom = c.zoom,
                        onScaleUpdate: (d) {
                          if (d.pointerCount >= 2 && c.canZoom) {
                            c.setZoom(_pinchStartZoom * d.scale);
                            _triggerPinchBadge();
                          }
                        },
                        onTapUp: (d) {
                          final nx = (d.localPosition.dx / frameW).clamp(
                            0.0,
                            1.0,
                          );
                          final ny = (d.localPosition.dy / frameH).clamp(
                            0.0,
                            1.0,
                          );
                          c.tapFocus(nx, ny, lock: false);
                        },
                        onLongPressStart: (d) {
                          final nx = (d.localPosition.dx / frameW).clamp(
                            0.0,
                            1.0,
                          );
                          final ny = (d.localPosition.dy / frameH).clamp(
                            0.0,
                            1.0,
                          );
                          c.tapFocus(nx, ny, lock: true);
                        },
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // 1. Full uncropped native GPU Texture (exact sensor aspect ratio — NEVER BoxFit.cover!)
                            Container(
                              color: const Color(0xFF0A0A09),
                              child: preview != null
                                  ? Texture(textureId: preview.textureId)
                                  : Center(
                                      child: c.errorMessage != null
                                          ? Padding(
                                              padding: const EdgeInsets.all(20),
                                              child: Text(
                                                c.errorMessage!,
                                                textAlign: TextAlign.center,
                                                style: StillText.monoSmall,
                                              ),
                                            )
                                          : const CircularProgressIndicator(
                                              strokeWidth: 1.5,
                                              color: StillColors.amber,
                                            ),
                                    ),
                            ),

                            // 2. Zebra / focus peaking over full sensor
                            if (s.showZebra || s.showFocusPeaking)
                              IgnorePointer(
                                child: CustomPaint(
                                  painter: AnalysisMaskPainter(
                                    analysis: c.analysis,
                                    showZebra: s.showZebra,
                                    showPeaking: s.showFocusPeaking,
                                  ),
                                ),
                              ),

                            // 3. Exact mathematical WYSIWYG aspect-ratio crop mask (all 7 ratios)
                            if (geom.hasCropMask)
                              IgnorePointer(
                                child: CustomPaint(
                                  painter: _WysiwygCropMaskPainter(
                                    cropRect: localCrop,
                                    aspectLabel: recipe.aspect.label,
                                  ),
                                ),
                              ),

                            // 4. Composition grid, spirit level & live date stamp positioned strictly inside exported cropRect
                            Positioned.fromRect(
                              rect: localCrop,
                              child: IgnorePointer(
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (s.grid != GridOverlay.none)
                                      CustomPaint(
                                        painter: GridOverlayPainter(s.grid),
                                      ),
                                    if (s.cameraExperiences)
                                      CustomPaint(
                                        painter: CameraExperienceOverlayPainter(
                                          c.activeCamera.experience,
                                        ),
                                      ),
                                    if (s.showLevel)
                                      CustomPaint(
                                        painter: SpiritLevelPainter(
                                          c.level.roll,
                                        ),
                                      ),
                                    if (showStamp)
                                      LiveDateStampOverlay(
                                        stamp: recipe.frame.stamp,
                                      ),
                                  ],
                                ),
                              ),
                            ),

                            // 5. Live histogram
                            if (s.showHistogram)
                              Positioned(
                                top: 8,
                                left: 8,
                                child: LiveHistogramWidget(
                                  analysis: c.analysis,
                                ),
                              ),

                            // 6. AE/AF lock pill & live REC badge
                            if (c.isRecording)
                              Positioned(
                                top: 8,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: StillColors.matteBlack
                                          .withValues(alpha: 0.78),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: const Color(0xFFD9534F),
                                        width: 0.9,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 7,
                                          height: 7,
                                          decoration: const BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: Color(0xFFD9534F),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'REC ${c.recordingElapsedLabel}',
                                          style: StillText.monoSmall.copyWith(
                                            color: StillColors.ivory,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            if (c.aeAfLocked)
                              Positioned(
                                top: 8,
                                right: 8,
                                child: GestureDetector(
                                  onTap: c.toggleAeAfLock,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: StillColors.amber,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'AE/AF LOCK',
                                      style: TextStyle(
                                        color: StillColors.matteBlack,
                                        fontFamily: StillText.mono,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                            // 7. Focus reticle at exact tapped sensor point
                            if (c.focusPoint != null)
                              Positioned(
                                left: c.focusPoint!.dx * frameW - 26,
                                top: c.focusPoint!.dy * frameH - 26,
                                child: IgnorePointer(
                                  child: Container(
                                    width: 52,
                                    height: 52,
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: c.aeAfLocked
                                            ? StillColors.amber
                                            : StillColors.ivory,
                                        width: 1.3,
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                            // 8. Transient magnification badge while pinching
                            if (_showPinchZoomBadge)
                              Center(
                                child: IgnorePointer(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: StillColors.matteBlack.withValues(
                                        alpha: 0.72,
                                      ),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: StillColors.amber.withValues(
                                          alpha: 0.6,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      c.isDigitalZoomActive
                                          ? '${c.zoom.toStringAsFixed(1)}× DIGITAL'
                                          : '${c.zoom.toStringAsFixed(1)}×',
                                      style: StillText.telemetry.copyWith(
                                        color: StillColors.amber,
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                            // 9. Frame pill only when border card is hidden so user can still reach Frame Studio
                            if (!hasBorderCard)
                              Positioned(
                                bottom: 8,
                                right: 8,
                                child: GestureDetector(
                                  onTap: _openFrameStudio,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: StillColors.matteBlack.withValues(
                                        alpha: 0.62,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: StillColors.graphiteLight,
                                        width: 0.7,
                                      ),
                                    ),
                                    child: Text(
                                      showStamp ? 'DATE BACK' : 'FRAME',
                                      style: StillText.monoSmall.copyWith(
                                        color: showStamp
                                            ? StillColors.amber
                                            : StillColors.ivory,
                                        fontSize: 9.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                            // 10. Timer countdown overlay
                            if (c.timerCountdown > 0)
                              GestureDetector(
                                onTap: c.cancelTimer,
                                child: Container(
                                  color: StillColors.matteBlack.withValues(
                                    alpha: 0.45,
                                  ),
                                  child: Center(
                                    child: Text(
                                      '${c.timerCountdown}',
                                      style: const TextStyle(
                                        color: StillColors.ivory,
                                        fontFamily: StillText.serif,
                                        fontSize: 72,
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                            // 11. Status toast banner
                            if (c.statusBanner != null)
                              Positioned(
                                top: 10,
                                left: 12,
                                right: 12,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: StillColors.matteBlack.withValues(
                                      alpha: 0.85,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: StillColors.amber.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    c.statusBanner!,
                                    textAlign: TextAlign.center,
                                    style: StillText.monoSmall.copyWith(
                                      color: StillColors.ivory,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Seamless signature metadata & date card directly beneath viewfinder (width matched!)
                  LiveFramePreviewBar(
                    frame: recipe.frame,
                    metadata: liveMeta,
                    recipeName: c.activeFilm.name,
                    frameNumber: c.filmRollStore.nextFrameNumber,
                    onTap: _openFrameStudio,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ------------------------------------------------------------- ZOOM STRIP
  Widget _buildZoomStrip() {
    final lens = c.activeLens;
    final showEvPill =
        c.mode != ShootingMode.manual && (lens?.supportsEv ?? false);
    final evActive = c.exposureBias.abs() > 0.05 || _showFilmEvSlider;
    final evStr = c.exposureBias == 0
        ? 'EV 0'
        : 'EV ${c.exposureBias > 0 ? "+" : ""}${c.exposureBias.toStringAsFixed(1)}';
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: CameraZoomControls(
            value: c.zoom,
            min: c.zoomMin,
            max: c.zoomMax,
            presets: c.zoomPresets,
            isDigitalOnly: c.isDigitalZoomActive,
            backLenses: c.capabilities?.orderedRearStops ?? const [],
            activeLens: c.activeLens,
            onChanged: c.canZoom ? c.setZoom : null,
            onSelectLens: c.isRecording ? null : c.selectLens,
          ),
        ),
        if (showEvPill) ...[
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => setState(() => _showFilmEvSlider = !_showFilmEvSlider),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: evActive
                    ? StillColors.amber.withValues(alpha: 0.16)
                    : StillColors.graphite,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: evActive ? StillColors.amber : StillColors.graphiteLight,
                  width: 0.8,
                ),
              ),
              child: Text(
                evStr,
                style: StillText.monoSmall.copyWith(
                  color: evActive ? StillColors.amber : StillColors.mutedSilver,
                  fontSize: 10,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFilmEvBar() {
    final lens = c.activeLens;
    if (lens == null || !lens.supportsEv) return const SizedBox.shrink();
    final minEv = lens.exposureBiasMin.clamp(-3.0, 0.0);
    final maxEv = lens.exposureBiasMax.clamp(0.0, 3.0);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: StillColors.graphite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: StillColors.graphiteLight, width: 0.8),
      ),
      child: Row(
        children: [
          Text(
            '${c.exposureBias >= 0 ? "+" : ""}${c.exposureBias.toStringAsFixed(1)} EV',
            style: StillText.monoSmall.copyWith(
              color: StillColors.amber,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          Expanded(
            child: Slider(
              value: c.exposureBias.clamp(minEv, maxEv),
              min: minEv,
              max: maxEv,
              onChanged: c.setExposureBias,
            ),
          ),
          GestureDetector(
            onTap: c.resetExposureBias,
            child: Text(
              'RESET',
              style: StillText.monoSmall.copyWith(
                color: StillColors.mutedSilver,
                fontSize: 9.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStillsOnlyVideoBanner() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: StillColors.graphite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: StillColors.amber.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${c.activeCamera.shortModelName} is stills-only. Enable Creative Video Sim to record film-graded video on your phone.',
              style: StillText.monoSmall.copyWith(
                color: StillColors.ivory,
                fontSize: 10,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _openCameraLibraryPopup(videoOnly: true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: StillColors.amber, width: 0.9),
              ),
              child: Text(
                'VIDEO CAMS',
                style: StillText.monoSmall.copyWith(
                  color: StillColors.amber,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => c.setCreativeVideoOverride(true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: StillColors.amber,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'ENABLE',
                style: StillText.monoSmall.copyWith(
                  color: StillColors.matteBlack,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _cycleQuickVideoFormat() {
    final lens = c.activeLens;
    if (lens == null || lens.videoModes.isEmpty) return;
    final s = c.settingsStore.settings;
    final combos = <(String, int)>[];
    for (final vm in lens.videoModes) {
      for (final f in vm.fps) {
        combos.add((vm.label, f));
      }
    }
    if (combos.isEmpty) return;
    final idx = combos.indexWhere(
      (e) => e.$1 == s.videoResolution && e.$2 == s.videoFps,
    );
    final next = combos[(idx + 1) % combos.length];
    c.setVideoResolution(next.$1).then((_) => c.setVideoFps(next.$2));
  }

  // ------------------------------------------------ FUJIFILM · LEICA · HASSELBLAD + HERITAGE
  Widget _buildManufacturerRow() {
    final activeMfg = c.activeCamera.manufacturer;
    final barMakers = <CameraManufacturer>[
      ...CameraManufacturer.primaryBar,
      if (!CameraManufacturer.primaryBar.contains(activeMfg)) activeMfg,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          ...barMakers.map((m) {
            final active = m == activeMfg;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => c.selectManufacturer(m),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                child: Text(
                  m.upperLabel,
                  style: StillText.dialLabel.copyWith(
                    color: active ? StillColors.amber : StillColors.mutedSilver,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            );
          }),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _openCameraLibraryPopup,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
              child: Text(
                'ALL',
                style: StillText.dialLabel.copyWith(
                  color: StillColors.dimSilver,
                  fontSize: 10.5,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ----------------------------- SINGLE CONTEXTUAL CAMERA · FILM SELECTOR PILL
  Widget _buildCameraAndFilmSelectorLine() {
    final showFilm = c.mode != ShootingMode.photo;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: StillColors.graphite.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(StillMotion.radiusPill),
          border: Border.all(color: StillColors.hairline, width: 0.8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _openCameraLibraryPopup,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          c.activeCamera.shortModelName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: StillColors.ivory,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.keyboard_arrow_down,
                        size: 14,
                        color: StillColors.dimSilver,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (showFilm) ...[
              Container(
                width: 1,
                height: 14,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: StillColors.hairline,
              ),
              Flexible(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openFilmPickerPopup,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Text(
                      c.activeFilm.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: StillColors.amber,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.25,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _openContextualToolsTray() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: StillColors.matteBlack,
      builder: (_) => ContextualToolsTray(
        controller: c,
        framePreviewEnabled: _showFramePreview,
        onToggleFramePreview: (v) => setState(() => _showFramePreview = v),
        onOpenFrameStudio: _openFrameStudio,
        onOpenIconicKits: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => CameraKitsScreen(controller: c)),
        ),
        onOpenRecipeStudio: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => RecipeStudioScreen(controller: c)),
        ),
      ),
    );
  }

  // ---------------------------------------------------------- SHUTTER DECK
  Widget _buildShutterDeck({required bool compact}) {
    final latest = c.filmRollStore.latest;
    final thumbPath =
        latest?.thumbnailPath != null &&
            File(latest!.thumbnailPath!).existsSync()
        ? latest.thumbnailPath!
        : latest?.displayPath;
    final shutterSize = compact ? 64.0 : 72.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Recent photo thumbnail -> Film Roll
          GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => FilmRollScreen(controller: c)),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: StillColors.graphite,
                    border: Border.all(
                      color: StillColors.graphiteLight,
                      width: 1.2,
                    ),
                    image: thumbPath != null && File(thumbPath).existsSync()
                        ? DecorationImage(
                            image: FileImage(File(thumbPath)),
                            fit: BoxFit.cover,
                          )
                        : null,
                  ),
                  child: thumbPath == null
                      ? const Icon(
                          Icons.photo_library_outlined,
                          size: 19,
                          color: StillColors.mutedSilver,
                        )
                      : null,
                ),
                if (c.processingCount > 0)
                  const SizedBox(
                    width: 50,
                    height: 50,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: StillColors.amber,
                    ),
                  ),
              ],
            ),
          ),

          // Tactile circular shutter (Photo) or Record/Stop button (Video)
          GestureDetector(
            onTap: c.isVideoMode
                ? (c.canRecordVideo || c.isRecording
                      ? c.toggleVideoRecording
                      : () => c.showBanner(c.activeCamera.videoCapabilityNote))
                : (c.capturing ? null : c.triggerShutter),
            child: AnimatedScale(
              duration: const Duration(milliseconds: 90),
              scale: (c.capturing || c.isRecording) ? 0.94 : 1.0,
              child: Container(
                width: shutterSize,
                height: shutterSize,
                padding: EdgeInsets.all(c.isRecording ? 16 : 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: c.isVideoMode
                        ? const Color(0xFFD9534F)
                        : StillColors.ivory,
                    width: 2.2,
                  ),
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  decoration: BoxDecoration(
                    shape: BoxShape.rectangle,
                    borderRadius: BorderRadius.circular(
                      c.isRecording ? 8 : shutterSize,
                    ),
                    color: c.isVideoMode
                        ? (c.canRecordVideo || c.isRecording
                              ? const Color(0xFFD9534F)
                              : StillColors.graphiteLight)
                        : (c.capturing ? StillColors.amber : StillColors.ivory),
                  ),
                ),
              ),
            ),
          ),

          // Camera flip
          SizedBox(
            width: 46,
            height: 46,
            child: IconButton(
              tooltip: 'Switch Camera',
              icon: Icon(
                Icons.cameraswitch_outlined,
                color: c.isRecording
                    ? StillColors.dimSilver
                    : StillColors.ivory,
                size: 25,
              ),
              onPressed: c.isRecording ? null : c.flipCamera,
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------- MODE BAR
  Widget _buildModeBar() {
    Widget item(ShootingMode m, String label) {
      final active = c.mode == m;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (m == ShootingMode.manual) {
            setState(() => _manualControlsExpanded = true);
          } else {
            setState(() => _manualControlsExpanded = false);
          }
          c.setShootingMode(m);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Text(
            label,
            style: StillText.dialLabel.copyWith(
              fontSize: 12.5,
              color: active ? StillColors.amber : StillColors.mutedSilver,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      );
    }

    Widget mediaChip(CaptureMedia m, String label) {
      final active = c.media == m;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: c.isRecording ? null : () => c.setCaptureMedia(m),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
            color: active ? StillColors.amber : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: StillText.monoSmall.copyWith(
              fontSize: 10,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? StillColors.matteBlack : StillColors.mutedSilver,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: StillColors.graphite,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: StillColors.graphiteLight, width: 0.7),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                mediaChip(CaptureMedia.photo, 'STILL'),
                mediaChip(CaptureMedia.video, 'VIDEO'),
              ],
            ),
          ),
          const SizedBox(width: 10),
          item(ShootingMode.photo, 'AUTO'),
          item(ShootingMode.film, 'FILM'),
          item(ShootingMode.manual, 'PRO'),
        ],
      ),
    );
  }

  // -------------------------------------------------------- POPUPS & SHEETS
  void _openCameraLibraryPopup({bool videoOnly = false}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: StillColors.matteBlack,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.86,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          child: CameraLibraryScreen(
            controller: c,
            initialVideoOnly: videoOnly,
          ),
        ),
      ),
    );
  }

  void _openFilmPickerPopup() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: StillColors.matteBlack,
      builder: (_) => FilmPickerSheet(controller: c),
    );
  }

  void _openFullViewfinderQuickSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: StillColors.matteBlack,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: StillColors.graphiteLight,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              _buildManufacturerRow(),
              const SizedBox(height: 10),
              _buildModeBar(),
              const SizedBox(height: 12),
              if (c.mode == ShootingMode.manual)
                ManualControlsPanel(controller: c),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openFrameStudio();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: StillColors.ivory,
                        side: const BorderSide(
                          color: StillColors.graphiteLight,
                        ),
                      ),
                      child: const Text(
                        'FRAME & DATE',
                        style: StillText.monoSmall,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => SettingsScreen(controller: c),
                          ),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: StillColors.amber,
                        side: BorderSide(
                          color: StillColors.amber.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Text(
                        'SETTINGS',
                        style: StillText.monoSmall.copyWith(
                          color: StillColors.amber,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------- PERMISSION VIEW
  Widget _buildPermissionView() {
    final denied = c.permission.cameraDenied;
    return Scaffold(
      backgroundColor: StillColors.matteBlack,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('STILL.', style: StillText.brand),
              const SizedBox(height: 20),
              const Text(
                'Camera access is required to compose and capture photographs.',
                textAlign: TextAlign.center,
                style: StillText.editorialTitle,
              ),
              const SizedBox(height: 12),
              const Text(
                'All image processing runs locally on your device. STILL. never uploads photographs or collects analytics.',
                textAlign: TextAlign.center,
                style: StillText.monoSmall,
              ),
              const SizedBox(height: 28),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: StillColors.amber,
                  foregroundColor: StillColors.matteBlack,
                ),
                onPressed: denied ? c.openSystemSettings : c.retryPermission,
                child: Text(
                  denied ? 'OPEN SYSTEM SETTINGS' : 'GRANT CAMERA ACCESS',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openFrameStudio() async {
    final lens = c.activeLens;
    final sample = CaptureMetadata(
      iso: c.telemetry.iso ?? 100,
      exposureSeconds: c.telemetry.exposureSeconds ?? (1 / 250),
      focalLengthMm: lens?.focalLengthMm ?? 28,
      focalLength35mm: lens?.focalLength35mm ?? 28,
      aperture: lens?.aperture ?? 1.8,
      dateTime: DateTime.now(),
    );
    final updated = await Navigator.of(context).push<FrameSettings>(
      MaterialPageRoute(
        builder: (_) => FrameStudioScreen(
          initial: c.activeRecipe.frame,
          sampleMeta: sample,
          recipeName: c.activeFilm.name,
          frameNumber: c.filmRollStore.nextFrameNumber,
        ),
      ),
    );
    if (updated != null) {
      await c.applyFrameOverride(updated);
    }
  }
}

/// Paints exact dimmed matte regions outside [cropRect] plus crisp ivory
/// framing lines so the user sees the exact exported aspect composition.
class _WysiwygCropMaskPainter extends CustomPainter {
  final Rect cropRect;
  final String aspectLabel;

  const _WysiwygCropMaskPainter({
    required this.cropRect,
    required this.aspectLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final dim = Paint()..color = StillColors.matteBlack.withValues(alpha: 0.62);
    // Top, bottom, left, right dimmed bands around cropRect
    if (cropRect.top > 0) {
      canvas.drawRect(Rect.fromLTRB(0, 0, size.width, cropRect.top), dim);
    }
    if (cropRect.bottom < size.height) {
      canvas.drawRect(
        Rect.fromLTRB(0, cropRect.bottom, size.width, size.height),
        dim,
      );
    }
    if (cropRect.left > 0) {
      canvas.drawRect(
        Rect.fromLTRB(0, cropRect.top, cropRect.left, cropRect.bottom),
        dim,
      );
    }
    if (cropRect.right < size.width) {
      canvas.drawRect(
        Rect.fromLTRB(
          cropRect.right,
          cropRect.top,
          size.width,
          cropRect.bottom,
        ),
        dim,
      );
    }

    // Crisp composition boundary
    canvas.drawRect(
      cropRect,
      Paint()
        ..color = StillColors.ivory.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    // Subtle aspect label tucked inside top-right corner of the crop boundary
    final tp = TextPainter(
      text: TextSpan(
        text: aspectLabel,
        style: StillText.monoSmall.copyWith(
          color: StillColors.amber.withValues(alpha: 0.85),
          fontSize: 9.5,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(cropRect.right - tp.width - 6, cropRect.top + 5));
  }

  @override
  bool shouldRepaint(covariant _WysiwygCropMaskPainter old) =>
      old.cropRect != cropRect || old.aspectLabel != aspectLabel;
}
