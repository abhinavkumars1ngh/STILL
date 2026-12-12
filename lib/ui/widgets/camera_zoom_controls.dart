import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/camera/camera_capabilities.dart';
import '../theme/still_theme.dart';

/// Minimalist, tactile zoom bar matching STILL.'s reference layout (`1×  2×  3×`).
///
/// Positioned *outside* the viewfinder so it never obscures the photograph:
/// - Tap any preset (`0.5×`, `1×`, `2×`, `3×`) for instant zoom; tap `1×` to reset.
/// - Drag horizontally across the bar for smooth continuous magnification.
/// - When multiple rear physical lenses exist, displays compact native lens
///   switchers alongside digital zoom presets.
class CameraZoomControls extends StatefulWidget {
  final double value;
  final double min;
  final double max;
  final List<double>? presets;
  final bool isDigitalOnly;
  final List<CameraLensInfo> backLenses;
  final CameraLensInfo? activeLens;
  final ValueChanged<double>? onChanged;
  final ValueChanged<CameraLensInfo>? onSelectLens;

  const CameraZoomControls({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    this.presets,
    this.isDigitalOnly = false,
    this.backLenses = const [],
    this.activeLens,
    required this.onChanged,
    this.onSelectLens,
  });

  @override
  State<CameraZoomControls> createState() => _CameraZoomControlsState();
}

class _CameraZoomControlsState extends State<CameraZoomControls> {
  double _dragStartZoom = 1.0;

  bool _isClose(double a, double b) => (a - b).abs() < 0.08;

  String _formatZoom(double z) {
    final rounded = (z * 10).round() / 10.0;
    if ((rounded - rounded.round()).abs() < 0.05) {
      return '${rounded.round()}×';
    }
    return '${rounded.toStringAsFixed(1)}×';
  }

  @override
  Widget build(BuildContext context) {
    final canZoom = widget.onChanged != null && widget.max > widget.min;
    final showMultiLens = widget.activeLens?.isBack == true &&
        widget.backLenses.length > 1 &&
        widget.onSelectLens != null;

    if (!canZoom && !showMultiLens) return const SizedBox.shrink();

    final effectivePresets = widget.presets ??
        <double>[
          if (widget.min <= 0.65) 0.5,
          if (1.0 >= widget.min && 1.0 <= widget.max) 1.0,
          if (2.0 >= widget.min && 2.0 <= widget.max) 2.0,
          if (3.0 >= widget.min && 3.0 <= widget.max) 3.0,
        ];
    final matchesAnyPreset =
        effectivePresets.any((p) => _isClose(widget.value, p));

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: canZoom ? (_) => _dragStartZoom = widget.value : null,
      onHorizontalDragUpdate: canZoom
          ? (d) {
              final factor = 1.0 + (d.primaryDelta ?? 0) / 140.0;
              _dragStartZoom =
                  (_dragStartZoom * factor).clamp(widget.min, widget.max);
              widget.onChanged!(_dragStartZoom);
            }
          : null,
      child: SizedBox(
        height: 32,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Native multi-lens quick switcher (0.5× Ultrawide, 1× Main, 3× 64MP Tele/Hybrid)
            if (showMultiLens) ...[
              ...widget.backLenses.map((cam) {
                final active = cam.id == widget.activeLens?.id;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onSelectLens!(cam);
                  },
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          cam.shortFocalLabel,
                          style: StillText.telemetry.copyWith(
                            color: active
                                ? StillColors.amber
                                : StillColors.mutedSilver,
                            fontSize: 12.5,
                            fontWeight:
                                active ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                        if (active && cam.hybridSubtitle != null)
                          Text(
                            cam.hybridSubtitle!,
                            style: StillText.monoSmall.copyWith(
                              color: StillColors.amber,
                              fontSize: 7.5,
                              letterSpacing: 0.6,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }),
              if (canZoom && !matchesAnyPreset)
                Container(
                  width: 1,
                  height: 12,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: StillColors.graphiteLight,
                ),
            ],

            // Hardware-honest zoom presets (shown on single-lens devices like iPhone SE 2020)
            if (canZoom && !showMultiLens) ...[
              ...effectivePresets.map((p) {
                final active = _isClose(widget.value, p);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onChanged!(p.clamp(widget.min, widget.max));
                  },
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                    child: Text(
                      _formatZoom(p),
                      style: StillText.telemetry.copyWith(
                        fontSize: 13,
                        color: active
                            ? StillColors.amber
                            : StillColors.mutedSilver,
                        fontWeight:
                            active ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                );
              }),

              // Exact continuous zoom badge when pinched between presets (tap to reset to 1×)
              if (!matchesAnyPreset)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onChanged!(1.0.clamp(widget.min, widget.max));
                  },
                  child: Container(
                    margin: const EdgeInsets.only(left: 4),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: StillColors.graphite,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: StillColors.amber.withValues(alpha: 0.7),
                          width: 0.8),
                    ),
                    child: Text(
                      widget.isDigitalOnly
                          ? '${_formatZoom(widget.value)} DIG'
                          : _formatZoom(widget.value),
                      style: StillText.monoSmall.copyWith(
                        color: StillColors.amber,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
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
}
