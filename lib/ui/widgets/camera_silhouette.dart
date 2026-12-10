import 'package:flutter/material.dart';

import '../../core/camera_profiles/camera_profile.dart';
import '../theme/still_theme.dart';

/// Original minimalist line-art silhouettes for each camera body archetype.
class CameraSilhouette extends StatelessWidget {
  final CameraSilhouetteKind kind;
  final double width;
  final double height;
  final Color color;

  const CameraSilhouette({
    super.key,
    required this.kind,
    this.width = 76,
    this.height = 48,
    this.color = StillColors.ivory,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, height),
      painter: _SilhouettePainter(kind, color),
    );
  }
}

class _SilhouettePainter extends CustomPainter {
  final CameraSilhouetteKind kind;
  final Color color;
  const _SilhouettePainter(this.kind, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color.withValues(alpha: 0.88)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final subtle = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final accent = Paint()
      ..color = StillColors.amber
      ..style = PaintingStyle.fill;

    switch (kind) {
      case CameraSilhouetteKind.compactRangefinder:
        // Clean flat-top compact body (X100VI / Q3)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.08, h * 0.22, w * 0.84, h * 0.66),
            const Radius.circular(5),
          ),
          stroke,
        );
        // Top dials
        canvas.drawRect(Rect.fromLTWH(w * 0.66, h * 0.14, w * 0.14, h * 0.08), subtle);
        // Optical finder window
        canvas.drawRect(Rect.fromLTWH(w * 0.17, h * 0.30, w * 0.13, h * 0.14), subtle);
        // Center-right lens
        canvas.drawCircle(Offset(w * 0.52, h * 0.56), h * 0.24, stroke);
        canvas.drawCircle(Offset(w * 0.52, h * 0.56), h * 0.14, subtle);
        canvas.drawCircle(Offset(w * 0.78, h * 0.34), 2.2, accent);

      case CameraSilhouetteKind.classicRangefinder:
        // Iconic rounded-end rangefinder (M11 / M6 / M3 / X-Pro3)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.06, h * 0.22, w * 0.88, h * 0.66),
            Radius.circular(h * 0.18),
          ),
          stroke,
        );
        // Rangefinder windows
        canvas.drawRect(Rect.fromLTWH(w * 0.18, h * 0.28, w * 0.14, h * 0.13), subtle);
        canvas.drawRect(Rect.fromLTWH(w * 0.42, h * 0.28, w * 0.11, h * 0.11), subtle);
        // Lens mount
        canvas.drawCircle(Offset(w * 0.50, h * 0.58), h * 0.24, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.58), h * 0.14, subtle);
        canvas.drawCircle(Offset(w * 0.76, h * 0.36), 2.4, accent);

      case CameraSilhouetteKind.slrMirrorless:
        // Center EVF hump SLR silhouette (X-T5 / SL3 / X-S20)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.08, h * 0.28, w * 0.84, h * 0.62),
            const Radius.circular(5),
          ),
          stroke,
        );
        // Center prism hump
        final hump = Path()
          ..moveTo(w * 0.34, h * 0.28)
          ..lineTo(w * 0.40, h * 0.12)
          ..lineTo(w * 0.60, h * 0.12)
          ..lineTo(w * 0.66, h * 0.28);
        canvas.drawPath(hump, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.60), h * 0.23, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.60), h * 0.13, subtle);
        canvas.drawCircle(Offset(w * 0.78, h * 0.38), 2.2, accent);

      case CameraSilhouetteKind.mediumFormatModern:
        // Sculpted deep-grip medium format (GFX 100 II / X2D 100C)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.07, h * 0.24, w * 0.86, h * 0.66),
            const Radius.circular(6),
          ),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.33, h * 0.11, w * 0.34, h * 0.13),
            const Radius.circular(3),
          ),
          stroke,
        );
        canvas.drawCircle(Offset(w * 0.50, h * 0.58), h * 0.26, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.58), h * 0.16, subtle);
        canvas.drawCircle(Offset(w * 0.20, h * 0.36), 2.2, accent);

      case CameraSilhouetteKind.modularBack:
        // Sleek compact modular digital back (907X & CFV 100C)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.18, h * 0.14, w * 0.64, h * 0.74),
            const Radius.circular(5),
          ),
          stroke,
        );
        canvas.drawCircle(Offset(w * 0.50, h * 0.52), h * 0.26, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.52), h * 0.15, subtle);
        canvas.drawCircle(Offset(w * 0.72, h * 0.26), 2.2, accent);

      case CameraSilhouetteKind.mediumFormatCube:
        // Classic 6x6 mechanical cube (500C/M / 503CW)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.20, h * 0.16, w * 0.60, h * 0.72),
            const Radius.circular(3),
          ),
          stroke,
        );
        // Waist-level finder hood
        canvas.drawLine(Offset(w * 0.24, h * 0.16), Offset(w * 0.28, h * 0.08), subtle);
        canvas.drawLine(Offset(w * 0.76, h * 0.16), Offset(w * 0.72, h * 0.08), subtle);
        canvas.drawLine(Offset(w * 0.28, h * 0.08), Offset(w * 0.72, h * 0.08), subtle);
        // Large central Zeiss-style barrel
        canvas.drawCircle(Offset(w * 0.50, h * 0.54), h * 0.27, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.54), h * 0.17, subtle);
        canvas.drawCircle(Offset(w * 0.71, h * 0.76), 2.2, accent);

      case CameraSilhouetteKind.panoramic:
        // Wide-chassis panoramic rangefinder (XPan)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.03, h * 0.26, w * 0.94, h * 0.56),
            const Radius.circular(5),
          ),
          stroke,
        );
        canvas.drawRect(Rect.fromLTWH(w * 0.12, h * 0.33, w * 0.14, h * 0.12), subtle);
        canvas.drawCircle(Offset(w * 0.52, h * 0.55), h * 0.21, stroke);
        canvas.drawCircle(Offset(w * 0.52, h * 0.55), h * 0.12, subtle);
        canvas.drawCircle(Offset(w * 0.86, h * 0.38), 2.2, accent);
    }
  }

  @override
  bool shouldRepaint(covariant _SilhouettePainter old) =>
      old.kind != kind || old.color != color;
}
