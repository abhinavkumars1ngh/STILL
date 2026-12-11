import 'package:flutter/material.dart';

import '../../core/camera_profiles/camera_profile.dart';
import '../theme/still_theme.dart';

/// Original minimalist line-art silhouettes for every camera body archetype.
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
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.08, h * 0.22, w * 0.84, h * 0.66),
            const Radius.circular(5),
          ),
          stroke,
        );
        canvas.drawRect(Rect.fromLTWH(w * 0.66, h * 0.14, w * 0.14, h * 0.08), subtle);
        canvas.drawRect(Rect.fromLTWH(w * 0.17, h * 0.30, w * 0.13, h * 0.14), subtle);
        canvas.drawCircle(Offset(w * 0.52, h * 0.56), h * 0.24, stroke);
        canvas.drawCircle(Offset(w * 0.52, h * 0.56), h * 0.14, subtle);
        canvas.drawCircle(Offset(w * 0.78, h * 0.34), 2.2, accent);

      case CameraSilhouetteKind.classicRangefinder:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.06, h * 0.22, w * 0.88, h * 0.66),
            Radius.circular(h * 0.18),
          ),
          stroke,
        );
        canvas.drawRect(Rect.fromLTWH(w * 0.18, h * 0.28, w * 0.14, h * 0.13), subtle);
        canvas.drawRect(Rect.fromLTWH(w * 0.42, h * 0.28, w * 0.11, h * 0.11), subtle);
        canvas.drawCircle(Offset(w * 0.50, h * 0.58), h * 0.24, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.58), h * 0.14, subtle);
        canvas.drawCircle(Offset(w * 0.76, h * 0.36), 2.4, accent);

      case CameraSilhouetteKind.slrMirrorless:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.08, h * 0.28, w * 0.84, h * 0.62),
            const Radius.circular(5),
          ),
          stroke,
        );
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
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.20, h * 0.16, w * 0.60, h * 0.72),
            const Radius.circular(3),
          ),
          stroke,
        );
        canvas.drawLine(Offset(w * 0.24, h * 0.16), Offset(w * 0.28, h * 0.08), subtle);
        canvas.drawLine(Offset(w * 0.76, h * 0.16), Offset(w * 0.72, h * 0.08), subtle);
        canvas.drawLine(Offset(w * 0.28, h * 0.08), Offset(w * 0.72, h * 0.08), subtle);
        canvas.drawCircle(Offset(w * 0.50, h * 0.54), h * 0.27, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.54), h * 0.17, subtle);
        canvas.drawCircle(Offset(w * 0.71, h * 0.76), 2.2, accent);

      case CameraSilhouetteKind.panoramic:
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

      case CameraSilhouetteKind.tlr:
        // Twin-lens reflex: tall vertical body with stacked viewing + taking lenses
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.26, h * 0.08, w * 0.48, h * 0.84),
            const Radius.circular(4),
          ),
          stroke,
        );
        canvas.drawCircle(Offset(w * 0.50, h * 0.34), h * 0.14, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.68), h * 0.15, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.68), h * 0.08, subtle);
        canvas.drawCircle(Offset(w * 0.67, h * 0.18), 2.0, accent);

      case CameraSilhouetteKind.pointAndShoot:
        // Sleek pocket clamshell / sliding-door compact (Contax T2, Mju-II, Yashica T4)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.10, h * 0.24, w * 0.80, h * 0.58),
            Radius.circular(h * 0.22),
          ),
          stroke,
        );
        canvas.drawRect(Rect.fromLTWH(w * 0.19, h * 0.32, w * 0.16, h * 0.11), subtle);
        canvas.drawCircle(Offset(w * 0.56, h * 0.54), h * 0.20, stroke);
        canvas.drawCircle(Offset(w * 0.56, h * 0.54), h * 0.11, subtle);
        canvas.drawCircle(Offset(w * 0.78, h * 0.36), 2.0, accent);

      case CameraSilhouetteKind.instantFolding:
        // Polaroid SX-70 / SLR 680 iconic folding wedge
        final wedge = Path()
          ..moveTo(w * 0.14, h * 0.84)
          ..lineTo(w * 0.86, h * 0.84)
          ..lineTo(w * 0.76, h * 0.58)
          ..lineTo(w * 0.50, h * 0.14)
          ..lineTo(w * 0.24, h * 0.58)
          ..close();
        canvas.drawPath(wedge, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.50), h * 0.15, stroke);
        canvas.drawLine(Offset(w * 0.22, h * 0.74), Offset(w * 0.78, h * 0.74), subtle);
        canvas.drawCircle(Offset(w * 0.68, h * 0.66), 2.2, accent);

      case CameraSilhouetteKind.instantBox:
        // Classic instant / toy box camera (Polaroid 600, Instax, Holga)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.16, h * 0.16, w * 0.68, h * 0.70),
            const Radius.circular(6),
          ),
          stroke,
        );
        canvas.drawRect(Rect.fromLTWH(w * 0.24, h * 0.24, w * 0.22, h * 0.12), subtle);
        canvas.drawCircle(Offset(w * 0.52, h * 0.58), h * 0.21, stroke);
        canvas.drawLine(Offset(w * 0.24, h * 0.80), Offset(w * 0.76, h * 0.80), subtle);
        canvas.drawCircle(Offset(w * 0.72, h * 0.30), 2.2, accent);

      case CameraSilhouetteKind.largeFormatView:
        // 4x5 field / monorail view camera with pleated bellows
        canvas.drawRect(Rect.fromLTWH(w * 0.10, h * 0.18, w * 0.16, h * 0.62), stroke);
        canvas.drawRect(Rect.fromLTWH(w * 0.70, h * 0.24, w * 0.16, h * 0.50), stroke);
        // Bellows taper
        final bellows = Path()
          ..moveTo(w * 0.26, h * 0.22)
          ..lineTo(w * 0.70, h * 0.30)
          ..lineTo(w * 0.70, h * 0.68)
          ..lineTo(w * 0.26, h * 0.76)
          ..close();
        canvas.drawPath(bellows, subtle);
        // Monorail / flatbed base
        canvas.drawLine(Offset(w * 0.06, h * 0.84), Offset(w * 0.94, h * 0.84), stroke);
        canvas.drawCircle(Offset(w * 0.86, h * 0.49), 2.4, accent);

      case CameraSilhouetteKind.halfFrame:
        // Compact vertical-frame 35mm (Pentax 17 / Olympus PEN FT)
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.10, h * 0.22, w * 0.80, h * 0.64),
            const Radius.circular(5),
          ),
          stroke,
        );
        // Vertical portrait viewfinder window
        canvas.drawRect(Rect.fromLTWH(w * 0.18, h * 0.28, w * 0.10, h * 0.18), subtle);
        canvas.drawCircle(Offset(w * 0.54, h * 0.56), h * 0.22, stroke);
        canvas.drawCircle(Offset(w * 0.54, h * 0.56), h * 0.12, subtle);
        canvas.drawCircle(Offset(w * 0.78, h * 0.34), 2.2, accent);
    }
  }

  @override
  bool shouldRepaint(covariant _SilhouettePainter old) =>
      old.kind != kind || old.color != color;
}
