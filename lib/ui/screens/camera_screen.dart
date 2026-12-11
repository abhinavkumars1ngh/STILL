import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/camera/capture_controller.dart';
import '../../core/camera_profiles/camera_manufacturer.dart';
import '../../core/frame/frame_settings.dart';
import '../../core/metadata/capture_metadata.dart';
import '../../core/storage/settings_store.dart';
import '../theme/still_theme.dart';
import '../widgets/manual_controls_panel.dart';
import '../widgets/camera_zoom_controls.dart';
import '../widgets/viewfinder_overlays.dart';
import 'camera_library_screen.dart';
import 'film_picker_sheet.dart';
import 'film_roll_screen.dart';
import 'frame_studio_screen.dart';
import 'recipe_studio_screen.dart';
import 'settings_screen.dart';

/// Primary STILL. camera screen — strictly following the minimalist physical
/// camera reference design and optimised for compact screens (iPhone SE 2020).
///
/// Experience: Choose a camera → Choose a film if desired → Take a photograph.
class CameraScreen extends StatefulWidget {
  final CameraController controller;
  const CameraScreen({super.key, required this.controller});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  bool _manualControlsExpanded = true;
  double _pinchStartZoom = 1.0;

  CameraController get c => widget.controller;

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
            child: Column(
              children: [
                _buildTopBar(),
                _buildTelemetryStrip(),
                Expanded(child: _buildViewfinderArea()),
                if (c.mode == ShootingMode.manual && _manualControlsExpanded)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: ManualControlsPanel(controller: c),
                  ),
                SizedBox(height: compact ? 6 : 10),
                _buildManufacturerRow(),
                SizedBox(height: compact ? 5 : 8),
                _buildCameraModelPill(),
                if (c.mode == ShootingMode.film) ...[
                  SizedBox(height: compact ? 6 : 9),
                  _buildFilmProfilePill(),
                ],
                if (c.mode == ShootingMode.manual) ...[
                  SizedBox(height: compact ? 5 : 8),
                  _buildManualRecipeLink(),
                ],
                SizedBox(height: compact ? 8 : 12),
                _buildShutterDeck(compact: compact),
                SizedBox(height: compact ? 6 : 10),
                _buildModeBar(),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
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
                style: StillText.monoSmall
                    .copyWith(color: StillColors.amber, fontSize: 10),
              ),
            ),
          ],
          const Spacer(),
          if (lens?.flash == true)
            IconButton(
              tooltip: 'Flash',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                flashIcon,
                size: 20,
                color: c.flashMode == FlashMode.off
                    ? StillColors.ivory
                    : StillColors.amber,
              ),
              onPressed: c.cycleFlash,
            ),
          IconButton(
            tooltip: 'Settings',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.settings_outlined,
                size: 20, color: StillColors.ivory),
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

    final isoText = isoVal != null ? 'ISO ${isoVal.round()}' : 'ISO —';
    final ssText = MetaFormat.shutterShort(ssVal);
    final wbText = kelvinVal != null ? '${kelvinVal.round()}K' : 'AWB';
    final fmtText = (s.captureRaw && lens?.raw == true)
        ? (s.captureFormat == 'heif' && lens?.heif == true ? 'RAW+H' : 'RAW+J')
        : (s.captureFormat == 'heif' && lens?.heif == true ? 'HEIF' : 'JPEG');

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (c.mode == ShootingMode.manual) {
          setState(() => _manualControlsExpanded = !_manualControlsExpanded);
        } else {
          _openFrameStudio();
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              isoText,
              style: StillText.telemetry.copyWith(
                color: c.manualExposure ? StillColors.amber : StillColors.ivory,
              ),
            ),
            Text(
              ssText,
              style: StillText.telemetry.copyWith(
                color: c.manualExposure ? StillColors.amber : StillColors.ivory,
              ),
            ),
            Text(
              wbText,
              style: StillText.telemetry.copyWith(
                color: c.manualWb ? StillColors.amber : StillColors.ivory,
              ),
            ),
            Text(
              fmtText,
              style: StillText.telemetry.copyWith(
                color: (s.captureRaw && lens?.raw == true)
                    ? StillColors.amber
                    : StillColors.ivory,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------- VIEWFINDER
  Widget _buildViewfinderArea() {
    final s = c.settingsStore.settings;
    final recipe = c.activeRecipe;
    final preview = c.preview;
    final lens = c.activeLens;
    final showStamp = recipe.frame.style == FrameStyle.analogueDateBack ||
        recipe.frame.stamp.enabled;
    final hasBorderCard = recipe.frame.style != FrameStyle.clean &&
        recipe.frame.style != FrameStyle.analogueDateBack;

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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.vertical(
                top: const Radius.circular(6),
                bottom: Radius.circular(hasBorderCard ? 0 : 6),
              ),
              child: LayoutBuilder(
                builder: (ctx, box) => GestureDetector(
                  onScaleStart: (_) => _pinchStartZoom = c.zoom,
                  onScaleUpdate: (d) {
                    if (d.pointerCount >= 2) c.setZoom(_pinchStartZoom * d.scale);
                  },
                  onTapUp: (d) {
                    final nx =
                        (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
                    final ny =
                        (d.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
                    c.tapFocus(nx, ny, lock: false);
                  },
                  onLongPressStart: (d) {
                    final nx =
                        (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
                    final ny =
                        (d.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
                    c.tapFocus(nx, ny, lock: true);
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Native GPU Texture
                      Container(
                        color: const Color(0xFF0A0A09),
                        child: preview != null
                            ? FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: preview.width.toDouble(),
                                  height: preview.height.toDouble(),
                                  child: Texture(textureId: preview.textureId),
                                ),
                              )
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

                      // Subtle panoramic / square aspect letterbox guides when non-native aspect selected
                      if (recipe.aspect.label == '65:24' ||
                          recipe.aspect.label == '1:1' ||
                          recipe.aspect.label == '16:9')
                        IgnorePointer(
                          child: _AspectGuideMask(aspectLabel: recipe.aspect.label),
                        ),

                      // Zebra / focus peaking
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

                      // Composition grid
                      if (s.grid != GridOverlay.none)
                        IgnorePointer(
                          child: CustomPaint(
                            painter: GridOverlayPainter(s.grid),
                          ),
                        ),

                      // Spirit level
                      if (s.showLevel)
                        IgnorePointer(
                          child: CustomPaint(
                            painter: SpiritLevelPainter(c.level.roll),
                          ),
                        ),

                      // Live histogram
                      if (s.showHistogram)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: LiveHistogramWidget(analysis: c.analysis),
                        ),

                      // AE/AF lock pill
                      if (c.aeAfLocked)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: GestureDetector(
                            onTap: c.toggleAeAfLock,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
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

                      // Focus reticle
                      if (c.focusPoint != null)
                        Positioned(
                          left: c.focusPoint!.dx * box.maxWidth - 26,
                          top: c.focusPoint!.dy * box.maxHeight - 26,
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

                      // Live Date Stamp
                      if (showStamp)
                        LiveDateStampOverlay(stamp: recipe.frame.stamp),

                      if (c.zoomMax > c.zoomMin && preview != null)
                        Positioned(
                          bottom: c.activeLens?.isBack == true &&
                                  (c.capabilities?.backCameras.length ?? 0) > 1
                              ? 48 : 10,
                          left: 12,
                          right: 12,
                          child: CameraZoomControls(
                            value: c.zoom, min: c.zoomMin, max: c.zoomMax,
                            onChanged: c.canZoom ? c.setZoom : null,
                          ),
                        ),

                      // Multi-lens switcher pills when multiple rear lenses exist
                      if (c.activeLens?.isBack == true &&
                          (c.capabilities?.backCameras.length ?? 0) > 1)
                        Positioned(
                          bottom: 10,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 3),
                              decoration: BoxDecoration(
                                color: StillColors.matteBlack
                                    .withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children:
                                    c.capabilities!.backCameras.map((cam) {
                                  final active = cam.id == c.activeLens?.id;
                                  return GestureDetector(
                                    onTap: () => c.selectLens(cam),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: active
                                            ? StillColors.amber
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        cam.shortFocalLabel,
                                        style: StillText.monoSmall.copyWith(
                                          color: active
                                              ? StillColors.matteBlack
                                              : StillColors.ivory,
                                          fontSize: 10.5,
                                          fontWeight: active
                                              ? FontWeight.w700
                                              : FontWeight.w400,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                        ),

                      // Frame button pill when clean border is active so user can still reach Frame Studio easily
                      if (!hasBorderCard)
                        Positioned(
                          bottom: 8,
                          right: 8,
                          child: GestureDetector(
                            onTap: _openFrameStudio,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: StillColors.matteBlack
                                    .withValues(alpha: 0.62),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: StillColors.graphiteLight,
                                    width: 0.7),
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

                      // Timer countdown overlay
                      if (c.timerCountdown > 0)
                        GestureDetector(
                          onTap: c.cancelTimer,
                          child: Container(
                            color:
                                StillColors.matteBlack.withValues(alpha: 0.45),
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

                      // Status toast banner
                      if (c.statusBanner != null)
                        Positioned(
                          top: 10,
                          left: 12,
                          right: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: StillColors.matteBlack
                                  .withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                  color:
                                      StillColors.amber.withValues(alpha: 0.6)),
                            ),
                            child: Text(
                              c.statusBanner!,
                              textAlign: TextAlign.center,
                              style: StillText.monoSmall
                                  .copyWith(color: StillColors.ivory),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Seamless signature metadata & date card directly beneath viewfinder
          LiveFramePreviewBar(
            frame: recipe.frame,
            metadata: liveMeta,
            recipeName: c.activeFilm.name,
            frameNumber: c.filmRollStore.nextFrameNumber,
            onTap: _openFrameStudio,
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------ FUJIFILM · LEICA · HASSELBLAD
  Widget _buildManufacturerRow() {
    final activeMfg = c.activeCamera.manufacturer;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: CameraManufacturer.values.map((m) {
          final active = m == activeMfg;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => c.selectManufacturer(m),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                m.upperLabel,
                style: StillText.dialLabel.copyWith(
                  color: active ? StillColors.amber : StillColors.mutedSilver,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ------------------------------------------------------- CAMERA MODEL PILL
  Widget _buildCameraModelPill() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CameraLibraryScreen(controller: c),
          ),
        ),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: StillColors.graphite,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: StillColors.graphiteLight, width: 0.9),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  c.activeCamera.modelName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: StillColors.ivory,
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              const Icon(Icons.keyboard_arrow_down,
                  color: StillColors.mutedSilver, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------- FILM / COLOUR PROFILE
  Widget _buildFilmProfilePill() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'FILM / COLOUR PROFILE',
            style: TextStyle(
              color: StillColors.mutedSilver,
              fontSize: 10.5,
              letterSpacing: 1.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 5),
          GestureDetector(
            onTap: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              backgroundColor: StillColors.matteBlack,
              builder: (_) => FilmPickerSheet(controller: c),
            ),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: StillColors.graphite,
                borderRadius: BorderRadius.circular(20),
                border:
                    Border.all(color: StillColors.graphiteLight, width: 0.9),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      c.activeFilm.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: StillColors.ivory,
                        fontSize: 15,
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down,
                      color: StillColors.mutedSilver, size: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildManualRecipeLink() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => RecipeStudioScreen(controller: c),
                ),
              ),
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: StillColors.graphite,
                  borderRadius: BorderRadius.circular(17),
                  border:
                      Border.all(color: StillColors.graphiteLight, width: 0.8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'CUSTOM RECIPE & .CUBE LUTS',
                      style: StillText.monoSmall
                          .copyWith(color: StillColors.amber, fontSize: 10.5),
                    ),
                    const Icon(Icons.tune,
                        color: StillColors.mutedSilver, size: 16),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------- SHUTTER DECK
  Widget _buildShutterDeck({required bool compact}) {
    final latest = c.filmRollStore.latest;
    final thumbPath = latest?.thumbnailPath != null &&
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
                        color: StillColors.graphiteLight, width: 1.2),
                    image: thumbPath != null && File(thumbPath).existsSync()
                        ? DecorationImage(
                            image: FileImage(File(thumbPath)),
                            fit: BoxFit.cover,
                          )
                        : null,
                  ),
                  child: thumbPath == null
                      ? const Icon(Icons.photo_library_outlined,
                          size: 19, color: StillColors.mutedSilver)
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

          // Tactile circular ivory shutter button
          GestureDetector(
            onTap: c.capturing ? null : c.triggerShutter,
            child: AnimatedScale(
              duration: const Duration(milliseconds: 90),
              scale: c.capturing ? 0.92 : 1.0,
              child: Container(
                width: shutterSize,
                height: shutterSize,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: StillColors.ivory, width: 2.2),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.capturing ? StillColors.amber : StillColors.ivory,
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
              icon: const Icon(Icons.cameraswitch_outlined,
                  color: StillColors.ivory, size: 25),
              onPressed: c.flipCamera,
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

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        item(ShootingMode.photo, 'PHOTO'),
        item(ShootingMode.film, 'FILM'),
        item(ShootingMode.manual, 'MANUAL'),
      ],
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
                    denied ? 'OPEN SYSTEM SETTINGS' : 'GRANT CAMERA ACCESS'),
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

/// Subtle translucent mask inside the viewfinder indicating wide panoramic
/// (65:24 XPan) or square (1:1 500C/M) crop framing.
class _AspectGuideMask extends StatelessWidget {
  final String aspectLabel;
  const _AspectGuideMask({required this.aspectLabel});

  @override
  Widget build(BuildContext context) {
    final barFraction = switch (aspectLabel) {
      '65:24' => 0.24,
      '16:9' => 0.14,
      '1:1' => 0.10,
      _ => 0.0,
    };
    if (barFraction <= 0) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (ctx, box) {
        final barH = box.maxHeight * barFraction;
        return Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: barH,
              child: Container(color: StillColors.matteBlack.withValues(alpha: 0.55)),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: barH,
              child: Container(color: StillColors.matteBlack.withValues(alpha: 0.55)),
            ),
            Positioned(
              top: barH + 6,
              right: 8,
              child: Text(
                aspectLabel,
                style: StillText.monoSmall.copyWith(
                  color: StillColors.amber.withValues(alpha: 0.85),
                  fontSize: 9.5,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
