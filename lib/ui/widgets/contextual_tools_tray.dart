import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/camera/capture_controller.dart';
import '../../core/film/aspect.dart';
import '../../core/storage/settings_store.dart';
import '../theme/still_theme.dart';

/// Reusable contextual camera tools tray — unfolds smoothly from the bottom
/// without interrupting the live preview or resetting camera state.
class ContextualToolsTray extends StatelessWidget {
  final CameraController controller;
  final bool framePreviewEnabled;
  final ValueChanged<bool> onToggleFramePreview;
  final VoidCallback onOpenFrameStudio;
  final VoidCallback onOpenIconicKits;
  final VoidCallback onOpenRecipeStudio;

  const ContextualToolsTray({
    super.key,
    required this.controller,
    required this.framePreviewEnabled,
    required this.onToggleFramePreview,
    required this.onOpenFrameStudio,
    required this.onOpenIconicKits,
    required this.onOpenRecipeStudio,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([controller, controller.settingsStore]),
      builder: (context, _) {
        final c = controller;
        final s = c.settingsStore.settings;
        final lens = c.activeLens;
        final aspects = <AspectOption>{
          c.activeCamera.recommendedAspect,
          AspectOption.r4x3,
          AspectOption.r3x2,
          AspectOption.r1x1,
          AspectOption.r6x7,
          AspectOption.r4x5,
          AspectOption.r16x9,
          AspectOption.r65x24,
        }.toList();

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Handle
                Center(
                  child: Container(
                    width: 36,
                    height: 3.5,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: StillColors.graphiteLight,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // Header
                Row(
                  children: [
                    Text(
                      c.isVideoMode ? 'VIDEO TOOLS' : 'CAMERA TOOLS',
                      style: StillText.monoSmall.copyWith(
                        color: StillColors.amber,
                        letterSpacing: 1.5,
                        fontSize: 11,
                      ),
                    ),
                    const Spacer(),
                    if (c.aeAfLocked)
                      _pill(
                        'UNLOCK AE/AF',
                        true,
                        () => c.toggleAeAfLock(),
                      )
                    else
                      _pill(
                        'AE/AF LOCK',
                        false,
                        () => c.toggleAeAfLock(),
                      ),
                  ],
                ),
                const SizedBox(height: 14),

                // Video-specific hardware controls when in Video mode
                if (c.isVideoMode && lens != null && lens.videoModes.isNotEmpty) ...[
                  _sectionLabel('RESOLUTION & FRAME RATE'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final vm in lens.videoModes)
                        _pill(
                          vm.label,
                          s.videoResolution == vm.label,
                          () => c.setVideoResolution(vm.label),
                        ),
                      for (final f in (lens.videoModeFor(s.videoResolution)?.fps ?? const [30]))
                        _pill(
                          '$f FPS',
                          s.videoFps == f,
                          () => c.setVideoFps(f),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _sectionLabel('STABILISATION, AUDIO & CODEC'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final stab in lens.videoStabilizationModes)
                        _pill(
                          'STAB ${stab.toUpperCase()}',
                          s.videoStabilization == stab,
                          () => c.setVideoStabilization(stab),
                        ),
                      _pill(
                        s.videoAudioEnabled ? 'MIC ON' : 'MIC MUTED',
                        s.videoAudioEnabled,
                        c.toggleVideoAudio,
                      ),
                      for (final codec in lens.videoCodecs)
                        _pill(
                          codec.toUpperCase(),
                          s.videoCodec == codec,
                          () => c.setVideoCodec(codec),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],

                // Composition & Aspect Ratio
                if (!c.isVideoMode) ...[
                  _sectionLabel('ASPECT RATIO'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in aspects)
                        _pill(
                          a.label,
                          c.activeRecipe.aspect == a,
                          () => c.updateActiveRecipe(
                            c.activeRecipe.copyWith(aspect: a),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],

                // Guides & Framing
                _sectionLabel('VIEWFINDER & GUIDES'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (!c.isVideoMode)
                      _pill(
                        framePreviewEnabled ? 'FRAMED PREVIEW' : 'CLEAN FINDER',
                        framePreviewEnabled,
                        () => onToggleFramePreview(!framePreviewEnabled),
                      ),
                    _pill(
                      'GRID: ${s.grid.name.toUpperCase()}',
                      s.grid != GridOverlay.none,
                      () {
                        final vals = GridOverlay.values;
                        final next = vals[(s.grid.index + 1) % vals.length];
                        c.settingsStore.update((cur) => cur.copyWith(grid: next));
                      },
                    ),
                    _pill(
                      'LEVEL',
                      s.showLevel,
                      () => c.settingsStore.update(
                        (cur) => cur.copyWith(showLevel: !cur.showLevel),
                      ),
                    ),
                    _pill(
                      'GUIDES',
                      s.cameraExperiences,
                      () => c.settingsStore.update(
                        (cur) => cur.copyWith(
                          cameraExperiences: !cur.cameraExperiences,
                        ),
                      ),
                    ),
                    if (!c.isVideoMode)
                      _pill(
                        c.timerSeconds == 0
                            ? 'TIMER OFF'
                            : 'TIMER ${c.timerSeconds}s',
                        c.timerSeconds > 0,
                        c.cycleTimer,
                      ),
                    if (!c.isVideoMode && lens?.raw == true)
                      _pill(
                        'RAW+J',
                        s.captureRaw,
                        () => c.settingsStore.update(
                          (cur) => cur.copyWith(captureRaw: !cur.captureRaw),
                        ),
                      ),
                    if (!c.isVideoMode && lens?.supportsHighResCapture == true)
                      _pill(
                        s.highResCapture
                            ? 'RES: ${lens!.highResLabel}'
                            : 'RES: STD',
                        s.highResCapture,
                        () => c.setHighResCapture(!s.highResCapture),
                      ),
                  ],
                ),
                const SizedBox(height: 16),

                // Studio shortcuts
                _sectionLabel('CREATIVE STUDIO'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _studioAction(
                        Icons.style_outlined,
                        'Iconic Kits',
                        () {
                          Navigator.pop(context);
                          onOpenIconicKits();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _studioAction(
                        Icons.filter_frames_outlined,
                        'Frame & Date',
                        () {
                          Navigator.pop(context);
                          onOpenFrameStudio();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _studioAction(
                        Icons.tune,
                        'Recipes & LUTs',
                        () {
                          Navigator.pop(context);
                          onOpenRecipeStudio();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sectionLabel(String text) => Text(
        text,
        style: StillText.monoSmall.copyWith(
          fontSize: 9.5,
          letterSpacing: 1.2,
          color: StillColors.dimSilver,
        ),
      );

  Widget _pill(String label, bool active, VoidCallback onTap) => GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: StillMotion.fast,
          curve: StillMotion.curve,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: active
                ? StillColors.amber.withValues(alpha: 0.16)
                : StillColors.graphite,
            borderRadius: BorderRadius.circular(StillMotion.radiusSm),
            border: Border.all(
              color: active ? StillColors.amber : StillColors.hairline,
              width: 0.9,
            ),
          ),
          child: Text(
            label,
            style: StillText.monoSmall.copyWith(
              fontSize: 10.5,
              color: active ? StillColors.amber : StillColors.ivory,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      );

  Widget _studioAction(IconData icon, String label, VoidCallback onTap) =>
      GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
          decoration: BoxDecoration(
            color: StillColors.graphite,
            borderRadius: BorderRadius.circular(StillMotion.radiusMd),
            border: Border.all(color: StillColors.hairline, width: 0.9),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: StillColors.ivory),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: StillText.monoSmall.copyWith(
                  fontSize: 10,
                  color: StillColors.ivory,
                ),
              ),
            ],
          ),
        ),
      );
}
