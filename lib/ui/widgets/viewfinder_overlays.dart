import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/camera/frame_analysis.dart';
import '../../core/camera_profiles/camera_profile.dart';
import '../../core/frame/date_stamp_formatter.dart';
import '../../core/frame/frame_settings.dart';
import '../../core/metadata/capture_metadata.dart';
import '../../core/storage/settings_store.dart';
import '../theme/still_theme.dart';

/// Composition grid painter (Rule of Thirds, Golden Ratio, Crosshair).
class GridOverlayPainter extends CustomPainter {
  final GridOverlay grid;
  const GridOverlayPainter(this.grid);

  @override
  void paint(Canvas canvas, Size size) {
    if (grid == GridOverlay.none) return;
    final paint = Paint()
      ..color = StillColors.ivory.withValues(alpha: 0.28)
      ..strokeWidth = 0.8;

    switch (grid) {
      case GridOverlay.thirds:
        for (final f in [1 / 3, 2 / 3]) {
          canvas.drawLine(
              Offset(size.width * f, 0), Offset(size.width * f, size.height), paint);
          canvas.drawLine(
              Offset(0, size.height * f), Offset(size.width, size.height * f), paint);
        }
      case GridOverlay.golden:
        for (final f in [0.382, 0.618]) {
          canvas.drawLine(
              Offset(size.width * f, 0), Offset(size.width * f, size.height), paint);
          canvas.drawLine(
              Offset(0, size.height * f), Offset(size.width, size.height * f), paint);
        }
      case GridOverlay.crosshair:
        final cx = size.width / 2, cy = size.height / 2;
        const arm = 18.0;
        canvas.drawLine(Offset(cx - arm, cy), Offset(cx + arm, cy), paint);
        canvas.drawLine(Offset(cx, cy - arm), Offset(cx, cy + arm), paint);
      case GridOverlay.none:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant GridOverlayPainter old) => old.grid != grid;
}

/// Minimalist digital spirit level centered in the viewfinder.
class SpiritLevelPainter extends CustomPainter {
  final double rollDegrees;
  const SpiritLevelPainter(this.rollDegrees);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final isLevel = rollDegrees.abs() <= 1.2;
    final color = isLevel
        ? StillColors.amber.withValues(alpha: 0.9)
        : StillColors.ivory.withValues(alpha: 0.55);

    // Fixed reference ticks
    final refPaint = Paint()
      ..color = StillColors.ivory.withValues(alpha: 0.35)
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(cx - 54, cy), Offset(cx - 38, cy), refPaint);
    canvas.drawLine(Offset(cx + 38, cy), Offset(cx + 54, cy), refPaint);

    // Rotating horizon bar
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(-rollDegrees.clamp(-35.0, 35.0) * math.pi / 180.0);
    final barPaint = Paint()
      ..color = color
      ..strokeWidth = isLevel ? 1.8 : 1.2;
    canvas.drawLine(const Offset(-32, 0), const Offset(32, 0), barPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SpiritLevelPainter old) =>
      (old.rollDegrees - rollDegrees).abs() > 0.25;
}

/// Live 64-bin luminance histogram widget.
class LiveHistogramWidget extends StatelessWidget {
  final FrameAnalysisResult? analysis;
  const LiveHistogramWidget({super.key, required this.analysis});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 112,
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: StillColors.matteBlack.withValues(alpha: 0.62),
        border: Border.all(color: StillColors.ivory.withValues(alpha: 0.2), width: 0.6),
        borderRadius: BorderRadius.circular(4),
      ),
      child: CustomPaint(
        painter: _HistogramPainter(analysis),
      ),
    );
  }
}

class _HistogramPainter extends CustomPainter {
  final FrameAnalysisResult? analysis;
  const _HistogramPainter(this.analysis);

  @override
  void paint(Canvas canvas, Size size) {
    final a = analysis;
    if (a == null) return;
    final bins = a.histogram;
    final barW = size.width / bins.length;
    final fill = Paint()..color = StillColors.ivory.withValues(alpha: 0.72);
    final warn = Paint()..color = StillColors.amber;

    for (var i = 0; i < bins.length; i++) {
      final h = bins[i].clamp(0.0, 1.0) * size.height;
      if (h <= 0.5) continue;
      final isClip = i >= 61 && a.clippedHighlights > 0.02;
      canvas.drawRect(
        Rect.fromLTWH(i * barW, size.height - h, math.max(1, barW - 0.3), h),
        isClip ? warn : fill,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HistogramPainter old) => old.analysis != analysis;
}

/// Zebra highlight warnings + focus peaking mask overlay over the viewfinder.
class AnalysisMaskPainter extends CustomPainter {
  final FrameAnalysisResult? analysis;
  final bool showZebra;
  final bool showPeaking;

  const AnalysisMaskPainter({
    required this.analysis,
    required this.showZebra,
    required this.showPeaking,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final a = analysis;
    if (a == null || a.width == 0 || a.height == 0) return;

    final sx = size.width / a.width;
    final sy = size.height / a.height;

    if (showZebra && a.zebraMask != null) {
      final zebra = a.zebraMask!;
      final p = Paint()..color = StillColors.amber.withValues(alpha: 0.65);
      // Subsample every 2 analysis pixels with diagonal stripe pattern
      for (var y = 0; y < a.height; y += 2) {
        final row = y * a.width;
        for (var x = 0; x < a.width; x += 2) {
          if (zebra[row + x] > 0 && ((x + y) & 3) == 0) {
            canvas.drawRect(
              Rect.fromLTWH(x * sx, y * sy, sx * 2.1, sy * 2.1),
              p,
            );
          }
        }
      }
    }

    if (showPeaking && a.peakingMask != null) {
      final peak = a.peakingMask!;
      final p = Paint()..color = const Color(0xFF4BE08E).withValues(alpha: 0.78);
      for (var y = 0; y < a.height; y += 2) {
        final row = y * a.width;
        for (var x = 0; x < a.width; x += 2) {
          if (peak[row + x] > 0) {
            canvas.drawRect(
              Rect.fromLTWH(x * sx, y * sy, sx * 1.8, sy * 1.8),
              p,
            );
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant AnalysisMaskPainter old) =>
      old.analysis != analysis ||
      old.showZebra != showZebra ||
      old.showPeaking != showPeaking;
}

/// Live quartz date-stamp overlay shown directly inside the viewfinder when
/// Style B or date stamp is active.
class LiveDateStampOverlay extends StatelessWidget {
  final DateStampSettings stamp;
  const LiveDateStampOverlay({super.key, required this.stamp});

  @override
  Widget build(BuildContext context) {
    final alignment = switch (stamp.corner) {
      StampCorner.topLeft => Alignment.topLeft,
      StampCorner.topRight => Alignment.topRight,
      StampCorner.bottomLeft => Alignment.bottomLeft,
      StampCorner.bottomRight => Alignment.bottomRight,
    };
    final baseColor = Color(stamp.color);
    final text = DateStampFormatter.format(DateTime.now(), stamp);
    return IgnorePointer(
      child: Align(
        alignment: alignment,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            text,
            style: TextStyle(
              color: baseColor.withValues(alpha: stamp.opacity.clamp(0.2, 1.0)),
              fontFamily: StillText.mono,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.6,
              shadows: stamp.glow > 0
                  ? [
                      Shadow(
                        color: baseColor.withValues(alpha: 0.85 * stamp.glow),
                        blurRadius: 8 * stamp.glow,
                      ),
                    ]
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact live signature card rendered beneath the viewfinder when a bordered
/// frame style (Nordic, Editorial, Contact Sheet, Instant Print) is active —
/// matching STILL.'s signature aesthetic and final exported output.
class LiveFramePreviewBar extends StatelessWidget {
  final FrameSettings frame;
  final CaptureMetadata metadata;
  final String recipeName;
  final int frameNumber;
  final VoidCallback? onTap;

  const LiveFramePreviewBar({
    super.key,
    required this.frame,
    required this.metadata,
    required this.recipeName,
    required this.frameNumber,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (frame.style == FrameStyle.clean ||
        frame.style == FrameStyle.analogueDateBack) {
      return const SizedBox.shrink();
    }

    final isDark = frame.style == FrameStyle.contactSheet;
    final bg = frame.backgroundColor != null
        ? Color(frame.backgroundColor!)
        : (isDark
            ? const Color(0xFF181816)
            : (frame.style == FrameStyle.instantPrint
                ? const Color(0xFFF2ECE0)
                : StillColors.ivory));
    final fg = frame.textColor != null
        ? Color(frame.textColor!)
        : (isDark ? StillColors.amber : const Color(0xFF1A1A18));
    final sub = fg.withValues(alpha: 0.68);

    final topRight = [MetaFormat.focal(metadata), MetaFormat.aperture(metadata)]
        .whereType<String>()
        .join(' · ');
    final botRight = [MetaFormat.isoText(metadata), MetaFormat.shutter(metadata)]
        .whereType<String>()
        .join(' · ');

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(6)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    frame.style == FrameStyle.contactSheet
                        ? '▸ ${frameNumber.toString().padLeft(2, '0')}A  ${recipeName.toUpperCase()}'
                        : (frame.signature.isEmpty ? 'STILL.' : frame.signature),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontFamily: frame.font == FrameFont.serif
                          ? StillText.serif
                          : null,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.4,
                    ),
                  ),
                  if (frame.showStyleLabel &&
                      frame.styleLabel.isNotEmpty &&
                      frame.style != FrameStyle.contactSheet)
                    Padding(
                      padding: const EdgeInsets.only(top: 1.5),
                      child: Text(
                        frame.styleLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: sub,
                          fontSize: 9.5,
                          letterSpacing: 0.9,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  if (frame.showDate)
                    Padding(
                      padding: const EdgeInsets.only(top: 1.5),
                      child: Text(
                        MetaFormat.longDate(metadata.dateTime),
                        style: TextStyle(
                          color: sub,
                          fontFamily: StillText.mono,
                          fontSize: 10,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (frame.showExposure && (topRight.isNotEmpty || botRight.isNotEmpty))
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (topRight.isNotEmpty)
                    Text(
                      topRight,
                      style: TextStyle(
                        color: fg,
                        fontFamily: StillText.mono,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  if (botRight.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        botRight,
                        style: TextStyle(
                          color: sub,
                          fontFamily: StillText.mono,
                          fontSize: 10,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Optional, non-blocking camera-specific viewfinder guides inspired by
/// rangefinder bright-line framelines, medium-format / TLR ground-glass
/// matte screens, half-frame masks, and large-format view camera grids.
class CameraExperienceOverlayPainter extends CustomPainter {
  final ShootingExperience experience;
  const CameraExperienceOverlayPainter(this.experience);

  @override
  void paint(Canvas canvas, Size size) {
    if (experience == ShootingExperience.standard ||
        experience == ShootingExperience.pointAndShoot ||
        experience == ShootingExperience.instant ||
        experience == ShootingExperience.panoramic) {
      return;
    }

    switch (experience) {
      case ShootingExperience.rangefinder:
        // Classic bright-line corner brackets + subtle central focus patch
        final line = Paint()
          ..color = StillColors.ivory.withValues(alpha: 0.36)
          ..strokeWidth = 1.0
          ..style = PaintingStyle.stroke;
        const inset = 10.0;
        const arm = 16.0;
        final l = inset, t = inset, r = size.width - inset, b = size.height - inset;
        // Top-left
        canvas.drawLine(Offset(l, t), Offset(l + arm, t), line);
        canvas.drawLine(Offset(l, t), Offset(l, t + arm), line);
        // Top-right
        canvas.drawLine(Offset(r - arm, t), Offset(r, t), line);
        canvas.drawLine(Offset(r, t), Offset(r, t + arm), line);
        // Bottom-left
        canvas.drawLine(Offset(l, b - arm), Offset(l, b), line);
        canvas.drawLine(Offset(l, b), Offset(l + arm, b), line);
        // Bottom-right
        canvas.drawLine(Offset(r - arm, b), Offset(r, b), line);
        canvas.drawLine(Offset(r, b - arm), Offset(r, b), line);
        // Subtle rangefinder focusing patch in centre
        final patch = Paint()
          ..color = StillColors.amber.withValues(alpha: 0.22)
          ..strokeWidth = 0.9
          ..style = PaintingStyle.stroke;
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(size.width / 2, size.height / 2),
            width: 24,
            height: 16,
          ),
          patch,
        );
      case ShootingExperience.mediumFormat:
        // Delicate Acute-Matte / ground-glass split-circle & hairlines
        final p = Paint()
          ..color = StillColors.ivory.withValues(alpha: 0.20)
          ..strokeWidth = 0.7
          ..style = PaintingStyle.stroke;
        final cx = size.width / 2;
        final cy = size.height / 2;
        canvas.drawCircle(Offset(cx, cy), 14, p);
        canvas.drawLine(Offset(cx - 24, cy), Offset(cx - 14, cy), p);
        canvas.drawLine(Offset(cx + 14, cy), Offset(cx + 24, cy), p);
        canvas.drawLine(Offset(cx, cy - 24), Offset(cx, cy - 14), p);
        canvas.drawLine(Offset(cx, cy + 14), Offset(cx, cy + 24), p);
      case ShootingExperience.halfFrame:
        // Subtle vertical centre alignment ticks for half-frame portrait composition
        final p = Paint()
          ..color = StillColors.amber.withValues(alpha: 0.32)
          ..strokeWidth = 1.0;
        final cx = size.width / 2;
        canvas.drawLine(Offset(cx, 6), Offset(cx, 16), p);
        canvas.drawLine(Offset(cx, size.height - 16), Offset(cx, size.height - 6), p);
      case ShootingExperience.largeFormat:
        // Ground-glass 4×5 architectural alignment grid (subtle)
        final p = Paint()
          ..color = StillColors.ivory.withValues(alpha: 0.16)
          ..strokeWidth = 0.7;
        for (var i = 1; i <= 3; i++) {
          final fx = size.width * (i / 4);
          final fy = size.height * (i / 4);
          canvas.drawLine(Offset(fx, 0), Offset(fx, size.height), p);
          canvas.drawLine(Offset(0, fy), Offset(size.width, fy), p);
        }
      case ShootingExperience.standard:
      case ShootingExperience.pointAndShoot:
      case ShootingExperience.instant:
      case ShootingExperience.panoramic:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant CameraExperienceOverlayPainter old) =>
      old.experience != experience;
}
