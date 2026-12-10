import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/camera/capture_controller.dart';
import '../../core/film/aspect.dart';
import '../../core/metadata/capture_metadata.dart';
import '../../core/storage/settings_store.dart';
import '../theme/still_theme.dart';

/// Collapsible professional camera controls panel.
/// Unsupported hardware controls are hidden or honestly marked unsupported —
/// never simulated. Fixed aperture is shown read-only as reported by hardware.
class ManualControlsPanel extends StatefulWidget {
  final CameraController controller;
  const ManualControlsPanel({super.key, required this.controller});

  @override
  State<ManualControlsPanel> createState() => _ManualControlsPanelState();
}

enum _ControlTab { ev, iso, shutter, focus, wb, tools }

class _ManualControlsPanelState extends State<ManualControlsPanel> {
  _ControlTab _tab = _ControlTab.ev;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final lens = c.activeLens;
    if (lens == null) return const SizedBox.shrink();

    final tabs = <_ControlTab>[
      _ControlTab.ev,
      if (lens.manualExposure) _ControlTab.iso,
      if (lens.manualExposure) _ControlTab.shutter,
      if (lens.manualFocus) _ControlTab.focus,
      if (lens.manualWhiteBalance) _ControlTab.wb,
      _ControlTab.tools,
    ];
    if (!tabs.contains(_tab)) _tab = _ControlTab.ev;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: StillColors.graphite.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: StillColors.graphiteLight, width: 0.8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Tab bar + fixed aperture readout
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: tabs.map((t) {
                      final active = _tab == t;
                      final label = switch (t) {
                        _ControlTab.ev => 'EV',
                        _ControlTab.iso => 'ISO',
                        _ControlTab.shutter => 'SS',
                        _ControlTab.focus => 'MF',
                        _ControlTab.wb => 'WB',
                        _ControlTab.tools => 'TOOLS',
                      };
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: GestureDetector(
                          onTap: () => setState(() => _tab = t),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: active
                                  ? StillColors.amber.withValues(alpha: 0.18)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: active
                                    ? StillColors.amber
                                    : StillColors.graphiteLight,
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              label,
                              style: StillText.monoSmall.copyWith(
                                color: active
                                    ? StillColors.amber
                                    : StillColors.mutedSilver,
                                fontWeight:
                                    active ? FontWeight.w700 : FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              if (lens.aperture != null)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    'f/${lens.aperture!.toStringAsFixed(1)} FIX',
                    style: StillText.monoSmall.copyWith(
                      color: StillColors.dimSilver,
                      fontSize: 10,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _buildTabBody(c),
        ],
      ),
    );
  }

  Widget _buildTabBody(CameraController c) {
    final lens = c.activeLens!;
    switch (_tab) {
      case _ControlTab.ev:
        return Row(
          children: [
            SizedBox(
              width: 58,
              child: Text(
                '${c.exposureBias >= 0 ? '+' : ''}${c.exposureBias.toStringAsFixed(1)} EV',
                style: StillText.telemetry.copyWith(
                  color: c.exposureBias != 0 ? StillColors.amber : StillColors.ivory,
                  fontSize: 11.5,
                ),
              ),
            ),
            Expanded(
              child: Slider(
                value: c.exposureBias
                    .clamp(lens.exposureBiasMin, lens.exposureBiasMax),
                min: lens.exposureBiasMin,
                max: lens.exposureBiasMax,
                onChanged: (v) => c.setExposureBias((v * 10).round() / 10.0),
              ),
            ),
            _smallAction('0 EV', () => c.setExposureBias(0)),
          ],
        );

      case _ControlTab.iso:
        // Log scale for smooth ISO control
        final minL = math.log(math.max(1.0, lens.minIso));
        final maxL = math.log(math.max(lens.minIso + 1, lens.maxIso));
        final curL =
            math.log(c.manualIso.clamp(lens.minIso, lens.maxIso)).clamp(minL, maxL);
        return Row(
          children: [
            SizedBox(
              width: 64,
              child: Text(
                c.manualExposure ? 'ISO ${c.manualIso.round()}' : 'AUTO',
                style: StillText.telemetry.copyWith(
                  color: c.manualExposure ? StillColors.amber : StillColors.ivory,
                  fontSize: 11.5,
                ),
              ),
            ),
            Expanded(
              child: Slider(
                value: curL,
                min: minL,
                max: maxL,
                onChanged: (v) => c.setManualIso(math.exp(v)),
              ),
            ),
            _smallAction(
              c.manualExposure ? 'AUTO' : 'MAN',
              () => c.manualExposure
                  ? c.setAutoExposure()
                  : c.setManualIso(c.telemetry.iso ?? c.manualIso),
            ),
          ],
        );

      case _ControlTab.shutter:
        final minL = math.log(math.max(1.0, lens.minExposureNs.toDouble()));
        final maxL = math.log(math.max(
            lens.minExposureNs + 1.0, lens.maxExposureNs.toDouble()));
        final curL = math
            .log(c.manualExposureNs
                .clamp(lens.minExposureNs, lens.maxExposureNs)
                .toDouble())
            .clamp(minL, maxL);
        return Row(
          children: [
            SizedBox(
              width: 64,
              child: Text(
                c.manualExposure
                    ? (MetaFormat.shutterSeconds(c.manualExposureNs / 1e9) ?? '—')
                    : 'AUTO',
                style: StillText.telemetry.copyWith(
                  color: c.manualExposure ? StillColors.amber : StillColors.ivory,
                  fontSize: 11.5,
                ),
              ),
            ),
            Expanded(
              child: Slider(
                value: curL,
                min: minL,
                max: maxL,
                onChanged: (v) => c.setManualShutterNs(math.exp(v).round()),
              ),
            ),
            _smallAction(
              c.manualExposure ? 'AUTO' : 'MAN',
              () => c.manualExposure
                  ? c.setAutoExposure()
                  : c.setManualShutterNs(c.manualExposureNs),
            ),
          ],
        );

      case _ControlTab.focus:
        return Row(
          children: [
            SizedBox(
              width: 64,
              child: Text(
                c.manualFocus
                    ? (c.manualFocusDistance > 0.95
                        ? 'INF'
                        : '${(c.manualFocusDistance * 100).round()}%')
                    : 'AF',
                style: StillText.telemetry.copyWith(
                  color: c.manualFocus ? StillColors.amber : StillColors.ivory,
                  fontSize: 11.5,
                ),
              ),
            ),
            Expanded(
              child: Slider(
                value: c.manualFocusDistance.clamp(0.0, 1.0),
                min: 0.0,
                max: 1.0,
                onChanged: c.setManualFocus,
              ),
            ),
            _smallAction(
              c.manualFocus ? 'AF' : 'MF',
              () => c.manualFocus
                  ? c.setAutoFocus()
                  : c.setManualFocus(c.telemetry.lensPosition ?? 0.5),
            ),
          ],
        );

      case _ControlTab.wb:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 62,
                  child: Text(
                    c.manualWb ? '${c.manualKelvin.round()}K' : 'AWB',
                    style: StillText.telemetry.copyWith(
                      color: c.manualWb ? StillColors.amber : StillColors.ivory,
                      fontSize: 11.5,
                    ),
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: c.manualKelvin.clamp(lens.kelvinMin, lens.kelvinMax),
                    min: lens.kelvinMin,
                    max: lens.kelvinMax,
                    onChanged: (v) => c.setManualWhiteBalance(kelvin: v),
                  ),
                ),
                _smallAction(
                  c.manualWb ? 'AWB' : 'MAN',
                  () => c.manualWb
                      ? c.setAutoWhiteBalance()
                      : c.setManualWhiteBalance(
                          kelvin: c.telemetry.kelvin ?? 5500),
                ),
              ],
            ),
            Row(
              children: [
                SizedBox(
                  width: 62,
                  child: Text(
                    'T ${c.manualTint >= 0 ? '+' : ''}${c.manualTint.round()}',
                    style: StillText.monoSmall,
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: c.manualTint.clamp(-100.0, 100.0),
                    min: -100,
                    max: 100,
                    onChanged: (v) => c.setManualWhiteBalance(tint: v),
                  ),
                ),
                _smallAction('0', () => c.setManualWhiteBalance(tint: 0)),
              ],
            ),
          ],
        );

      case _ControlTab.tools:
        final s = c.settingsStore.settings;
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _toolChip(
              'AE/AF LOCK',
              c.aeAfLocked,
              () => c.toggleAeAfLock(),
            ),
            _toolChip(
              'HISTO',
              s.showHistogram,
              () => c.settingsStore
                  .update((cur) => cur.copyWith(showHistogram: !cur.showHistogram)),
            ),
            _toolChip(
              'ZEBRA',
              s.showZebra,
              () => c.settingsStore
                  .update((cur) => cur.copyWith(showZebra: !cur.showZebra)),
            ),
            _toolChip(
              'PEAK',
              s.showFocusPeaking,
              () => c.settingsStore.update(
                  (cur) => cur.copyWith(showFocusPeaking: !cur.showFocusPeaking)),
            ),
            _toolChip(
              'LEVEL',
              s.showLevel,
              () => c.settingsStore
                  .update((cur) => cur.copyWith(showLevel: !cur.showLevel)),
            ),
            _toolChip(
              'GRID: ${s.grid.name.toUpperCase()}',
              s.grid != GridOverlay.none,
              () {
                const all = GridOverlay.values;
                final next = all[(all.indexOf(s.grid) + 1) % all.length];
                c.settingsStore.update((cur) => cur.copyWith(grid: next));
              },
            ),
            _toolChip(
              c.timerSeconds == 0 ? 'TIMER OFF' : 'TIMER ${c.timerSeconds}s',
              c.timerSeconds > 0,
              c.cycleTimer,
            ),
            _toolChip(
              'RATIO ${c.activeRecipe.aspect.label}',
              c.activeRecipe.aspect != AspectOption.r4x3,
              () {
                const all = AspectOption.values;
                final next =
                    all[(all.indexOf(c.activeRecipe.aspect) + 1) % all.length];
                c.updateActiveRecipe(c.activeRecipe.copyWith(aspect: next));
              },
            ),
          ],
        );
    }
  }

  Widget _smallAction(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          border: Border.all(color: StillColors.graphiteLight),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(label, style: StillText.monoSmall),
      ),
    );
  }

  Widget _toolChip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? StillColors.amber.withValues(alpha: 0.2)
              : StillColors.matteBlack,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? StillColors.amber : StillColors.graphiteLight,
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: StillText.monoSmall.copyWith(
            color: active ? StillColors.amber : StillColors.mutedSilver,
            fontSize: 10.5,
          ),
        ),
      ),
    );
  }
}
