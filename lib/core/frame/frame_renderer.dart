import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../metadata/capture_metadata.dart';
import 'date_stamp_formatter.dart';
import 'frame_settings.dart';

/// Pure geometry of a framed output image. Borders are ALWAYS added OUTSIDE
/// the source photograph (never cropping the image).
class FrameLayout {
  final int outputWidth;
  final int outputHeight;
  final Rect photoRect; // pixel coordinates of the photo inside output
  final double topBorder;
  final double bottomBorder;
  final double sideBorder;
  final Color backgroundColor;
  final Color primaryTextColor;
  final Color secondaryTextColor;

  const FrameLayout({
    required this.outputWidth,
    required this.outputHeight,
    required this.photoRect,
    required this.topBorder,
    required this.bottomBorder,
    required this.sideBorder,
    required this.backgroundColor,
    required this.primaryTextColor,
    required this.secondaryTextColor,
  });

  /// Computes exact pixel layout for a [photoWidth]×[photoHeight] photo.
  static FrameLayout compute({
    required int photoWidth,
    required int photoHeight,
    required FrameSettings settings,
  }) {
    final shortSide = math.min(photoWidth, photoHeight).toDouble();
    final scale = settings.borderScale.clamp(0.5, 2.0);

    double top = 0, bottom = 0, side = 0;
    Color bg = const Color(0xFFF6F4EE);
    Color fg = const Color(0xFF1A1A18);
    Color sub = const Color(0xFF6B6963);

    switch (settings.style) {
      case FrameStyle.clean:
      case FrameStyle.analogueDateBack:
        top = 0;
        bottom = 0;
        side = 0;
        bg = const Color(0xFF000000);
        break;
      case FrameStyle.nordicSignature:
        side = shortSide * 0.045 * scale;
        top = shortSide * 0.045 * scale;
        bottom = shortSide * 0.165 * scale;
        bg = const Color(0xFFF8F7F4);
        fg = const Color(0xFF181816);
        sub = const Color(0xFF6E6C66);
        break;
      case FrameStyle.editorial:
        side = shortSide * 0.075 * scale;
        top = shortSide * 0.075 * scale;
        bottom = shortSide * 0.21 * scale;
        bg = const Color(0xFFEAE6DC); // STILL. Ivory
        fg = const Color(0xFF161614);
        sub = const Color(0xFF65625A);
        break;
      case FrameStyle.contactSheet:
        side = shortSide * 0.055 * scale;
        top = shortSide * 0.095 * scale;
        bottom = shortSide * 0.115 * scale;
        bg = const Color(0xFF121210); // Matte black film base
        fg = const Color(0xFFD8AD72); // Film rebate amber
        sub = const Color(0xFFB8B8B2);
        break;
      case FrameStyle.instantPrint:
        side = shortSide * 0.068 * scale;
        top = shortSide * 0.072 * scale;
        bottom = shortSide * 0.265 * scale;
        bg = const Color(0xFFF2ECE0); // Warm paper
        fg = const Color(0xFF282622);
        sub = const Color(0xFF7A756B);
        break;
    }

    if (settings.backgroundColor != null) {
      bg = Color(settings.backgroundColor!);
    }
    if (settings.textColor != null) {
      fg = Color(settings.textColor!);
      sub = fg.withValues(alpha: 0.68);
    }

    final tPx = top.round();
    final bPx = bottom.round();
    final sPx = side.round();
    final outW = photoWidth + sPx * 2;
    final outH = photoHeight + tPx + bPx;

    return FrameLayout(
      outputWidth: outW,
      outputHeight: outH,
      photoRect: Rect.fromLTWH(
        sPx.toDouble(),
        tPx.toDouble(),
        photoWidth.toDouble(),
        photoHeight.toDouble(),
      ),
      topBorder: tPx.toDouble(),
      bottomBorder: bPx.toDouble(),
      sideBorder: sPx.toDouble(),
      backgroundColor: bg,
      primaryTextColor: fg,
      secondaryTextColor: sub,
    );
  }
}

/// Full-resolution frame & date-stamp renderer backed by `dart:ui` Canvas.
class FrameRenderer {
  const FrameRenderer._();

  static String? _fontFamily(FrameFont font) => switch (font) {
        FrameFont.serif => 'Georgia',
        FrameFont.mono => 'Courier',
        FrameFont.sans => null,
      };

  static String _monoFamily() => 'Courier';

  /// Renders [rgba] ([width]×[height], RGBA8888) into a framed RGBA8888 buffer
  /// at full output resolution. If [settings.isClean], returns the input buffer
  /// untouched.
  static Future<({Uint8List rgba, int width, int height})> renderFullRes({
    required Uint8List rgba,
    required int width,
    required int height,
    required FrameSettings settings,
    required CaptureMetadata metadata,
    required String recipeName,
    int frameNumber = 1,
  }) async {
    if (settings.isClean) {
      return (rgba: rgba, width: width, height: height);
    }

    final layout = FrameLayout.compute(
      photoWidth: width,
      photoHeight: height,
      settings: settings,
    );

    final srcImage = await _decodeRgbaImage(rgba, width, height);
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(
          0,
          0,
          layout.outputWidth.toDouble(),
          layout.outputHeight.toDouble(),
        ),
      );

      paintFrame(
        canvas: canvas,
        layout: layout,
        photoImage: srcImage,
        settings: settings,
        metadata: metadata,
        recipeName: recipeName,
        frameNumber: frameNumber,
      );

      final picture = recorder.endRecording();
      final outImage = await picture.toImage(layout.outputWidth, layout.outputHeight);
      picture.dispose();
      try {
        final byteData = await outImage.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (byteData == null) {
          throw StateError('Failed to read rendered frame bytes');
        }
        return (
          rgba: byteData.buffer.asUint8List(),
          width: layout.outputWidth,
          height: layout.outputHeight,
        );
      } finally {
        outImage.dispose();
      }
    } finally {
      srcImage.dispose();
    }
  }

  static Future<ui.Image> _decodeRgbaImage(Uint8List rgba, int w, int h) {
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      w,
      h,
      ui.PixelFormat.rgba8888,
      c.complete,
    );
    return c.future;
  }

  /// Paints the border, photo (if [photoImage] provided), typography and date
  /// stamp onto [canvas]. Shared by full-res rendering and live preview cards.
  static void paintFrame({
    required Canvas canvas,
    required FrameLayout layout,
    ui.Image? photoImage,
    required FrameSettings settings,
    required CaptureMetadata metadata,
    required String recipeName,
    int frameNumber = 1,
  }) {
    final outRect = Rect.fromLTWH(
      0,
      0,
      layout.outputWidth.toDouble(),
      layout.outputHeight.toDouble(),
    );

    // 1. Background
    if (settings.style != FrameStyle.clean &&
        settings.style != FrameStyle.analogueDateBack) {
      canvas.drawRect(outRect, Paint()..color = layout.backgroundColor);
    }

    // 2. Photo
    if (photoImage != null) {
      canvas.drawImageRect(
        photoImage,
        Rect.fromLTWH(0, 0, photoImage.width.toDouble(), photoImage.height.toDouble()),
        layout.photoRect,
        Paint()..filterQuality = FilterQuality.high,
      );
    }

    final shortSide = math.min(layout.photoRect.width, layout.photoRect.height);

    // 3. Style-specific frame typography & details
    switch (settings.style) {
      case FrameStyle.nordicSignature:
        _paintNordic(canvas, layout, settings, metadata, shortSide);
        break;
      case FrameStyle.editorial:
        _paintEditorial(canvas, layout, settings, metadata, recipeName, shortSide);
        break;
      case FrameStyle.contactSheet:
        _paintContactSheet(
            canvas, layout, settings, metadata, recipeName, frameNumber, shortSide);
        break;
      case FrameStyle.instantPrint:
        _paintInstantPrint(canvas, layout, settings, metadata, shortSide);
        break;
      case FrameStyle.analogueDateBack:
      case FrameStyle.clean:
        break;
    }

    // 4. Date stamp overlay (either Style B or explicitly enabled on another frame)
    final showStamp = settings.style == FrameStyle.analogueDateBack ||
        settings.stamp.enabled;
    if (showStamp) {
      _paintDateStamp(canvas, layout.photoRect, settings.stamp, metadata.dateTime, shortSide);
    }
  }

  static void _paintNordic(
    Canvas canvas,
    FrameLayout layout,
    FrameSettings s,
    CaptureMetadata meta,
    double shortSide,
  ) {
    final ts = s.textScale.clamp(0.6, 1.8);
    final sp = s.spacing.clamp(0.5, 2.0);
    final bottomTop = layout.photoRect.bottom;
    final bottomH = layout.bottomBorder;
    final left = layout.photoRect.left;
    final right = layout.photoRect.right;

    final sigText = s.signature.trim().isEmpty ? 'STILL.' : s.signature.trim();
    final styleText =
        s.showStyleLabel && s.styleLabel.trim().isNotEmpty ? s.styleLabel.trim() : '';
    final dateText = s.showDate ? MetaFormat.longDate(meta.dateTime) : '';
    final expLine = s.showExposure ? MetaFormat.exposureLine(meta) : '';

    final titleSize = shortSide * 0.029 * ts;
    final subSize = shortSide * 0.019 * ts;

    final leftPainters = <TextPainter>[
      _layoutText(
        sigText,
        TextStyle(
          color: layout.primaryTextColor,
          fontSize: titleSize,
          fontWeight: FontWeight.w500,
          letterSpacing: titleSize * 0.12,
          fontFamily: _fontFamily(s.font),
        ),
      ),
      if (styleText.isNotEmpty)
        _layoutText(
          styleText,
          TextStyle(
            color: layout.secondaryTextColor,
            fontSize: subSize * 0.92,
            letterSpacing: subSize * 0.08,
            fontFamily: _monoFamily(),
          ),
        ),
      if (dateText.isNotEmpty)
        _layoutText(
          dateText,
          TextStyle(
            color: layout.secondaryTextColor,
            fontSize: subSize,
            letterSpacing: subSize * 0.06,
            fontFamily: _monoFamily(),
          ),
        ),
    ];

    // Split exposure line into focal·aperture (top-right) and ISO·shutter (bottom-right)
    final topRightStr = [MetaFormat.focal(meta), MetaFormat.aperture(meta)]
        .whereType<String>()
        .join(' · ');
    final botRightStr = [MetaFormat.isoText(meta), MetaFormat.shutter(meta)]
        .whereType<String>()
        .join(' · ');

    final gap = shortSide * 0.009 * sp;
    final leftBlockH = leftPainters.fold<double>(0, (a, p) => a + p.height) +
        gap * (leftPainters.length - 1);
    var ly = bottomTop + (bottomH - leftBlockH) / 2;
    for (final p in leftPainters) {
      p.paint(canvas, Offset(left, ly));
      ly += p.height + gap;
    }

    if (s.showExposure && expLine.isNotEmpty) {
      if (topRightStr.isNotEmpty && botRightStr.isNotEmpty) {
        final tr = _layoutText(
          topRightStr,
          TextStyle(
            color: layout.primaryTextColor,
            fontSize: subSize * 1.05,
            fontWeight: FontWeight.w500,
            fontFamily: _monoFamily(),
          ),
        );
        final br = _layoutText(
          botRightStr,
          TextStyle(
            color: layout.secondaryTextColor,
            fontSize: subSize,
            fontFamily: _monoFamily(),
          ),
        );
        final rh = tr.height + gap + br.height;
        final ry = bottomTop + (bottomH - rh) / 2;
        tr.paint(canvas, Offset(right - tr.width, ry));
        br.paint(canvas, Offset(right - br.width, ry + tr.height + gap));
      } else {
        final er = _layoutText(
          expLine,
          TextStyle(
            color: layout.secondaryTextColor,
            fontSize: subSize,
            fontFamily: _monoFamily(),
          ),
        );
        er.paint(
          canvas,
          Offset(right - er.width, bottomTop + (bottomH - er.height) / 2),
        );
      }
    }
  }

  static void _paintEditorial(
    Canvas canvas,
    FrameLayout layout,
    FrameSettings s,
    CaptureMetadata meta,
    String recipeName,
    double shortSide,
  ) {
    final ts = s.textScale.clamp(0.6, 1.8);
    final sp = s.spacing.clamp(0.5, 2.0);
    final bottomTop = layout.photoRect.bottom;
    final bottomH = layout.bottomBorder;
    final cx = layout.outputWidth / 2;

    // Subtle hairline around photo
    canvas.drawRect(
      layout.photoRect,
      Paint()
        ..color = layout.primaryTextColor.withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, shortSide * 0.0015),
    );

    final titleStr = s.title.trim().isNotEmpty
        ? s.title.trim()
        : (s.signature.trim().isNotEmpty ? s.signature.trim() : 'STILL.');
    final captionStr = s.caption.trim();
    final metaParts = <String>[
      if (s.showDate) MetaFormat.longDate(meta.dateTime),
      if (s.showExposure && MetaFormat.exposureLine(meta).isNotEmpty)
        MetaFormat.exposureLine(meta),
      if (s.showRecipe && recipeName.isNotEmpty) recipeName.toUpperCase(),
    ];

    final painters = <TextPainter>[
      _layoutText(
        titleStr,
        TextStyle(
          color: layout.primaryTextColor,
          fontSize: shortSide * 0.032 * ts,
          fontFamily: _fontFamily(s.font),
          fontStyle: s.font == FrameFont.serif ? FontStyle.italic : FontStyle.normal,
          letterSpacing: shortSide * 0.002,
        ),
        maxWidth: layout.photoRect.width,
      ),
      if (captionStr.isNotEmpty)
        _layoutText(
          captionStr,
          TextStyle(
            color: layout.primaryTextColor.withValues(alpha: 0.8),
            fontSize: shortSide * 0.020 * ts,
            fontFamily: _fontFamily(s.font),
          ),
          maxWidth: layout.photoRect.width,
        ),
      if (metaParts.isNotEmpty)
        _layoutText(
          metaParts.join('  ·  '),
          TextStyle(
            color: layout.secondaryTextColor,
            fontSize: shortSide * 0.017 * ts,
            fontFamily: _monoFamily(),
            letterSpacing: shortSide * 0.0015,
          ),
          maxWidth: layout.photoRect.width,
        ),
    ];

    final gap = shortSide * 0.014 * sp;
    final totalH = painters.fold<double>(0, (a, p) => a + p.height) +
        gap * (painters.length - 1);
    var y = bottomTop + (bottomH - totalH) / 2;
    for (final p in painters) {
      p.paint(canvas, Offset(cx - p.width / 2, y));
      y += p.height + gap;
    }
  }

  static void _paintContactSheet(
    Canvas canvas,
    FrameLayout layout,
    FrameSettings s,
    CaptureMetadata meta,
    String recipeName,
    int frameNumber,
    double shortSide,
  ) {
    final ts = s.textScale.clamp(0.6, 1.8);
    final outW = layout.outputWidth.toDouble();
    final outH = layout.outputHeight.toDouble();

    // Optional sprocket holes along top and bottom film rebate
    if (s.filmEdge) {
      final holeW = shortSide * 0.036;
      final holeH = math.min(layout.topBorder * 0.34, shortSide * 0.024);
      final pitch = holeW * 1.9;
      final radius = Radius.circular(holeH * 0.22);
      final holePaint = Paint()..color = const Color(0xFF282825);
      final count = (outW / pitch).floor();
      final startX = (outW - (count * pitch - (pitch - holeW))) / 2;
      for (var i = 0; i < count; i++) {
        final x = startX + i * pitch;
        // top sprocket
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, layout.topBorder * 0.16, holeW, holeH),
            radius,
          ),
          holePaint,
        );
        // bottom sprocket
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, outH - layout.bottomBorder * 0.16 - holeH, holeW, holeH),
            radius,
          ),
          holePaint,
        );
      }
    }

    final frameLabel = '${frameNumber.toString().padLeft(2, '0')}A';
    final topStyle = TextStyle(
      color: layout.primaryTextColor,
      fontSize: shortSide * 0.020 * ts,
      fontWeight: FontWeight.w600,
      fontFamily: _monoFamily(),
      letterSpacing: shortSide * 0.002,
    );
    final botStyle = TextStyle(
      color: layout.secondaryTextColor,
      fontSize: shortSide * 0.018 * ts,
      fontFamily: _monoFamily(),
      letterSpacing: shortSide * 0.0015,
    );

    final left = layout.photoRect.left;
    final right = layout.photoRect.right;

    // Top rebate: frame number + film recipe name
    final topY = layout.topBorder * 0.56;
    final fnPainter = _layoutText('▸ $frameLabel', topStyle);
    fnPainter.paint(canvas, Offset(left, topY));

    if (s.showRecipe) {
      final stock = 'STILL  ${recipeName.toUpperCase()}';
      final stockPainter = _layoutText(stock, topStyle);
      stockPainter.paint(canvas, Offset(right - stockPainter.width, topY));
    }

    // Bottom rebate: date & exposure
    final botY = layout.photoRect.bottom + layout.bottomBorder * 0.14;
    if (s.showDate) {
      final dp = _layoutText(MetaFormat.longDate(meta.dateTime), botStyle);
      dp.paint(canvas, Offset(left, botY));
    }
    if (s.showExposure && MetaFormat.exposureLine(meta).isNotEmpty) {
      final ep = _layoutText(MetaFormat.exposureLine(meta), botStyle);
      ep.paint(canvas, Offset(right - ep.width, botY));
    }
  }

  static void _paintInstantPrint(
    Canvas canvas,
    FrameLayout layout,
    FrameSettings s,
    CaptureMetadata meta,
    double shortSide,
  ) {
    final ts = s.textScale.clamp(0.6, 1.8);
    final bottomTop = layout.photoRect.bottom;
    final bottomH = layout.bottomBorder;
    final cx = layout.outputWidth / 2;

    // Subtle inner bevel around instant photo opening
    canvas.drawRect(
      layout.photoRect,
      Paint()
        ..color = const Color(0xFF000000).withValues(alpha: 0.10)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, shortSide * 0.0025),
    );

    final caption = s.caption.trim().isNotEmpty
        ? s.caption.trim()
        : (s.showDate ? MetaFormat.longDate(meta.dateTime) : s.signature);
    if (caption.isEmpty) return;

    final p = _layoutText(
      caption,
      TextStyle(
        color: layout.primaryTextColor.withValues(alpha: 0.85),
        fontSize: shortSide * 0.032 * ts,
        fontFamily: _fontFamily(s.font),
        fontStyle: FontStyle.italic,
      ),
      maxWidth: layout.photoRect.width * 0.9,
    );
    p.paint(canvas, Offset(cx - p.width / 2, bottomTop + (bottomH - p.height) / 2));
  }

  static void _paintDateStamp(
    Canvas canvas,
    Rect photoRect,
    DateStampSettings stamp,
    DateTime dt,
    double shortSide,
  ) {
    final text = DateStampFormatter.format(dt, stamp);
    final fontSize = shortSide * stamp.size.clamp(0.018, 0.065);
    final baseColor = Color(stamp.color);
    final opacity = stamp.opacity.clamp(0.1, 1.0);
    final glowRadius = fontSize * 0.45 * stamp.glow.clamp(0.0, 1.0);

    final painter = _layoutText(
      text,
      TextStyle(
        color: baseColor.withValues(alpha: opacity),
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        fontFamily: _monoFamily(),
        letterSpacing: fontSize * 0.14,
        shadows: glowRadius > 0
            ? [
                Shadow(
                  color: baseColor.withValues(alpha: opacity * 0.85),
                  blurRadius: glowRadius,
                ),
                Shadow(
                  color: const Color(0xFFFF3D00).withValues(alpha: opacity * 0.55),
                  blurRadius: glowRadius * 1.9,
                ),
              ]
            : null,
      ),
    );

    final padX = shortSide * 0.042;
    final padY = shortSide * 0.038;
    final dx = switch (stamp.corner) {
      StampCorner.topLeft || StampCorner.bottomLeft => photoRect.left + padX,
      StampCorner.topRight || StampCorner.bottomRight =>
        photoRect.right - padX - painter.width,
    };
    final dy = switch (stamp.corner) {
      StampCorner.topLeft || StampCorner.topRight => photoRect.top + padY,
      StampCorner.bottomLeft || StampCorner.bottomRight =>
        photoRect.bottom - padY - painter.height,
    };

    painter.paint(canvas, Offset(dx, dy));
  }

  static TextPainter _layoutText(
    String text,
    TextStyle style, {
    double? maxWidth,
  }) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    );
    p.layout(maxWidth: maxWidth ?? double.infinity);
    return p;
  }
}
