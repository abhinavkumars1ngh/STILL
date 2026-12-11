import 'dart:ui';

import '../film/aspect.dart';

/// Exact mathematical mapping between the live native preview texture, the
/// Flutter viewfinder container, and the exported full-resolution crop.
///
/// Guarantees **What You See Is What You Get**:
/// 1. The full native sensor preview (`sensorWidth × sensorHeight`) is fitted
///    inside `containerSize` with `BoxFit.contain` semantics (never silently
///    cropped by `BoxFit.cover` and never stretched).
/// 2. The active [AspectOption] crop rectangle is computed with the exact same
///    [AspectOption.cropRect] formula used by `PixelPipeline` at export time,
///    so preview crop boundaries match exported pixel boundaries to within
///    sub-pixel rounding.
/// 3. Tap coordinates in container space map cleanly to normalised `[0..1]`
///    sensor coordinates for accurate tap-to-focus even with letterboxing.
class ViewfinderGeometry {
  /// Rendered sensor frame inside the container (exact sensor aspect ratio).
  final Rect sensorRect;

  /// Exact exported composition rectangle inside [sensorRect].
  final Rect cropRect;

  /// Normalised crop rectangle in `[0..1] × [0..1]` sensor space.
  final Rect normalizedCrop;

  const ViewfinderGeometry({
    required this.sensorRect,
    required this.cropRect,
    required this.normalizedCrop,
  });

  bool get hasCropMask =>
      (normalizedCrop.left > 0.002) ||
      (normalizedCrop.top > 0.002) ||
      (normalizedCrop.right < 0.998) ||
      (normalizedCrop.bottom < 0.998);

  static ViewfinderGeometry compute({
    required Size containerSize,
    required int sensorWidth,
    required int sensorHeight,
    required AspectOption aspect,
  }) {
    if (containerSize.width <= 0 ||
        containerSize.height <= 0 ||
        sensorWidth <= 0 ||
        sensorHeight <= 0) {
      return const ViewfinderGeometry(
        sensorRect: Rect.zero,
        cropRect: Rect.zero,
        normalizedCrop: Rect.fromLTWH(0, 0, 1, 1),
      );
    }

    // 1. Fit full sensor frame inside container without cropping or stretching.
    final sensorAspect = sensorWidth / sensorHeight;
    final containerAspect = containerSize.width / containerSize.height;
    double renderW, renderH;
    if (containerAspect > sensorAspect) {
      renderH = containerSize.height;
      renderW = renderH * sensorAspect;
    } else {
      renderW = containerSize.width;
      renderH = renderW / sensorAspect;
    }
    final sensorLeft = (containerSize.width - renderW) / 2.0;
    final sensorTop = (containerSize.height - renderH) / 2.0;
    final sensorRect = Rect.fromLTWH(sensorLeft, sensorTop, renderW, renderH);

    // 2. Compute exact crop using the same AspectOption.cropRect as PixelPipeline.
    final pxCrop = aspect.cropRect(sensorWidth, sensorHeight);
    final normL = pxCrop.x / sensorWidth;
    final normT = pxCrop.y / sensorHeight;
    final normW = pxCrop.w / sensorWidth;
    final normH = pxCrop.h / sensorHeight;
    final normRect = Rect.fromLTWH(normL, normT, normW, normH);

    final cropRect = Rect.fromLTWH(
      sensorRect.left + normL * sensorRect.width,
      sensorRect.top + normT * sensorRect.height,
      normW * sensorRect.width,
      normH * sensorRect.height,
    );

    return ViewfinderGeometry(
      sensorRect: sensorRect,
      cropRect: cropRect,
      normalizedCrop: normRect,
    );
  }

  /// Converts a local tap position inside `containerSize` to normalised
  /// `[0..1] × [0..1]` sensor coordinates, or null if outside [sensorRect].
  Offset? containerPointToSensorNormalized(Offset localPoint) {
    if (sensorRect.width <= 0 || sensorRect.height <= 0) return null;
    if (!sensorRect.contains(localPoint)) return null;
    final nx = ((localPoint.dx - sensorRect.left) / sensorRect.width)
        .clamp(0.0, 1.0);
    final ny = ((localPoint.dy - sensorRect.top) / sensorRect.height)
        .clamp(0.0, 1.0);
    return Offset(nx, ny);
  }

  /// Converts a normalised `[0..1]` sensor point back to container coordinates
  /// (for drawing the focus reticle at the exact tapped spot).
  Offset sensorNormalizedToContainer(Offset normPoint) => Offset(
        sensorRect.left + normPoint.dx * sensorRect.width,
        sensorRect.top + normPoint.dy * sensorRect.height,
      );
}
