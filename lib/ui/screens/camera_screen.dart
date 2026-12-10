import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/camera/capture_controller.dart';
import '../../core/frame/frame_settings.dart';
import '../../core/metadata/capture_metadata.dart';
import '../../core/storage/settings_store.dart';
import '../theme/still_theme.dart';
import '../widgets/manual_controls_panel.dart';
import '../widgets/viewfinder_overlays.dart';
import 'film_roll_screen.dart';
import 'frame_studio_screen.dart';
import 'recipe_studio_screen.dart';
import 'settings_screen.dart';

/// Primary STILL. camera screen, designed like a physical photographic
/// instrument and optimised for compact screens (iPhone SE 2020 4.7").
class CameraScreen extends StatefulWidget {
  final CameraController controller;
  const CameraScreen({super.key, required this.controller});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  bool _controlsExpanded = false;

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
        return Scaffold(
          backgroundColor: StillColors.matteBlack,
          body: SafeArea(
            child: Column(
              children: [
                _buildTopBar(),
                _buildTelemetryStrip(),
                Expanded(child: _buildViewfinderArea()),
                if (_controlsExpanded || c.mode == ShootingMode.manual)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: ManualControlsPanel(controller: c),
                  ),
                const SizedBox(height: 8),
                _buildRecipeDial(),
                const SizedBox(height: 10),
                _buildShutterDeck(),
                const SizedBox(height: 10),
                _buildModeBar(),
                const SizedBox(height: 6),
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
    final hasFrame = !c.activeRecipe.frame.isClean;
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
                    ? StillColors.mutedSilver
                    : StillColors.amber,
              ),
              onPressed: c.cycleFlash,
            ),
          IconButton(
            tooltip: 'Borders & Date Back',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.crop_original_outlined,
              size: 20,
              color: hasFrame ? StillColors.amber : StillColors.mutedSilver,
            ),
            onPressed: _openFrameStudio,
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
      onTap: () => setState(() => _controlsExpanded = !_controlsExpanded),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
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
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  fmtText,
                  style: StillText.telemetry.copyWith(
                    color: (s.captureRaw && lens?.raw == true)
                        ? StillColors.amber
                        : StillColors.ivory,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  (_controlsExpanded || c.mode == ShootingMode.manual)
                      ? Icons.expand_less
                      : Icons.expand_more,
                  size: 16,
                  color: StillColors.mutedSilver,
                ),
              ],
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

    // Portrait viewfinder aspect = short / long (e.g. 3/4 for 4:3, 1 for 1:1)
    final targetAspect = (1.0 / recipe.aspect.ratio).clamp(0.45, 1.0);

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
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: targetAspect,
                child: ClipRRect(
                  borderRadius: BorderRadius.vertical(
                    top: const Radius.circular(6),
                    bottom: Radius.circular(
                        recipe.frame.style == FrameStyle.clean ||
                                recipe.frame.style == FrameStyle.analogueDateBack
                            ? 6
                            : 0),
                  ),
                  child: LayoutBuilder(
                    builder: (ctx, box) => GestureDetector(
                      onTapDown: (d) {
                        final nx = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
                        final ny = (d.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
                        c.tapFocus(nx, ny, lock: false);
                      },
                      onLongPressStart: (d) {
                        final nx = (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
                        final ny = (d.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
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

                          // Multi-lens selector pills (only when multiple back lenses exist)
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
                                    children: c.capabilities!.backCameras
                                        .map((cam) {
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
                                            borderRadius:
                                                BorderRadius.circular(12),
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

                          // Timer countdown overlay
                          if (c.timerCountdown > 0)
                            GestureDetector(
                              onTap: c.cancelTimer,
                              child: Container(
                                color: StillColors.matteBlack
                                    .withValues(alpha: 0.45),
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
                                      color: StillColors.amber
                                          .withValues(alpha: 0.6)),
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
            ),
          ),

          // Live signature frame bar when bordered frame is active
          LiveFramePreviewBar(
            frame: recipe.frame,
            metadata: liveMeta,
            recipeName: recipe.name,
            frameNumber: c.filmRollStore.nextFrameNumber,
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------- RECIPE DIAL
  Widget _buildRecipeDial() {
    final recipes = c.recipeStore.allRecipes;
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(left: 16, right: 8),
              itemCount: recipes.length,
              itemBuilder: (ctx, i) {
                final r = recipes[i];
                final active = r.id == c.activeRecipe.id;
                final label = r.id.startsWith('builtin_')
                    ? r.profile.shortName
                    : r.name.toUpperCase();
                return GestureDetector(
                  onTap: () => c.selectRecipe(
                    r.copyWith(
                      aspect: c.activeRecipe.aspect,
                      frame: c.activeRecipe.frame,
                    ),
                  ),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    child: Text(
                      label,
                      style: StillText.dialLabel.copyWith(
                        color: active
                            ? StillColors.amber
                            : StillColors.mutedSilver,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          IconButton(
            tooltip: 'Recipe Studio & C1–C7',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.tune, color: StillColors.ivory, size: 19),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => RecipeStudioScreen(controller: c),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------- SHUTTER DECK
  Widget _buildShutterDeck() {
    final latest = c.filmRollStore.latest;
    final thumbPath = latest?.thumbnailPath != null &&
            File(latest!.thumbnailPath!).existsSync()
        ? latest.thumbnailPath!
        : latest?.displayPath;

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
                  width: 48,
                  height: 48,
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
                          size: 20, color: StillColors.mutedSilver)
                      : null,
                ),
                if (c.processingCount > 0)
                  const SizedBox(
                    width: 52,
                    height: 52,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: StillColors.amber,
                    ),
                  ),
              ],
            ),
          ),

          // Tactile circular shutter button
          GestureDetector(
            onTap: c.capturing ? null : c.triggerShutter,
            child: AnimatedScale(
              duration: const Duration(milliseconds: 90),
              scale: c.capturing ? 0.92 : 1.0,
              child: Container(
                width: 72,
                height: 72,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: StillColors.ivory, width: 2.2),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.capturing
                        ? StillColors.amber
                        : StillColors.ivory,
                  ),
                ),
              ),
            ),
          ),

          // Camera flip
          SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              tooltip: 'Switch Camera',
              icon: const Icon(Icons.cameraswitch_outlined,
                  color: StillColors.ivory, size: 26),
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
        onTap: () => c.setShootingMode(m),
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
        item(ShootingMode.auto, 'AUTO'),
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
                child: Text(denied ? 'OPEN SYSTEM SETTINGS' : 'GRANT CAMERA ACCESS'),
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
          recipeName: c.activeRecipe.name,
          frameNumber: c.filmRollStore.nextFrameNumber,
        ),
      ),
    );
    if (updated != null) {
      await c.updateActiveRecipe(c.activeRecipe.copyWith(frame: updated));
    }
  }
}
