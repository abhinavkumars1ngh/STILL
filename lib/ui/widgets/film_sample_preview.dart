import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/camera_profiles/camera_profile.dart';
import '../../core/camera_profiles/capture_configuration.dart';
import '../../core/film/color_pipeline.dart';
import '../../core/film/film_profile.dart';
import '../../core/frame/frame_settings.dart';
import '../theme/still_theme.dart';

/// Generates and caches consistent, LUT-graded miniature reference photographs
/// using the exact STILL. `ColorPipeline`. Using the same reference scene across
/// every camera and film thumbnail lets users immediately see how each look
/// treats sky blues, foliage greens, warm highlights, skin tones, and shadows.
class FilmSampleCache {
  FilmSampleCache._();

  static const int w = 96;
  static const int h = 68;
  static Uint8List? _baseScene;
  static final Map<String, ui.Image> _cache = {};

  /// Synthesises a balanced, photographic street/café reference scene:
  /// azure sky gradient, sunlit ivory stucco facade, warm terracotta awning,
  /// botanical foliage, warm portrait-skin accent, deep shadow archway, and a
  /// glowing tungsten café lamp.
  static Uint8List _referenceScene() {
    if (_baseScene != null) return _baseScene!;
    final buf = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      final ny = y / (h - 1);
      for (var x = 0; x < w; x++) {
        final nx = x / (w - 1);
        double r, g, b;

        if (ny < 0.32) {
          // Clear daylight sky gradient
          final t = ny / 0.32;
          r = 92 + 78 * t;
          g = 142 + 56 * t;
          b = 206 + 26 * t;
        } else if (ny < 0.72) {
          // Sunlit warm stucco wall
          r = 228 - 18 * nx;
          g = 216 - 20 * nx;
          b = 194 - 22 * nx;

          // Deep café doorway shadow on left-center
          if (nx > 0.16 && nx < 0.48 && ny > 0.40) {
            r = 28 + 18 * (nx - 0.16);
            g = 30 + 16 * (nx - 0.16);
            b = 34 + 14 * (nx - 0.16);
            // Warm tungsten pendant lamp inside doorway
            final dx = (nx - 0.32) * 1.4, dy = (ny - 0.50);
            final d = math.sqrt(dx * dx + dy * dy);
            if (d < 0.14) {
              final glow = math.pow(1 - d / 0.14, 2).toDouble();
              r = (r + 235 * glow).clamp(0, 255);
              g = (g + 182 * glow).clamp(0, 255);
              b = (b + 100 * glow).clamp(0, 255);
            }
          }

          // Terracotta café awning stripe
          if (nx > 0.12 && nx < 0.54 && ny > 0.32 && ny < 0.41) {
            final stripe = ((nx * 24).floor() % 2 == 0);
            r = stripe ? 186 : 236;
            g = stripe ? 74 : 228;
            b = stripe ? 58 : 212;
          }

          // Lush green foliage cluster on right
          final fx = (nx - 0.74) * 1.2, fy = (ny - 0.52) * 1.4;
          final fd = math.sqrt(fx * fx + fy * fy);
          if (fd < 0.24) {
            final shade = 0.65 + 0.35 * (1 - fd / 0.24);
            final leaf = math.sin(nx * 45) * math.cos(ny * 45) * 14;
            r = (66 * shade + leaf).clamp(15, 220);
            g = (128 * shade + leaf).clamp(25, 230);
            b = (62 * shade + leaf * 0.5).clamp(15, 200);
          }

          // Warm portrait-skin tone swatch/figure hint
          final sx = (nx - 0.59) * 2.1, sy = (ny - 0.58) * 1.6;
          if (sx * sx + sy * sy < 0.045) {
            r = 216;
            g = 166;
            b = 136;
          }
        } else {
          // Cool slate cobblestone street
          final t = (ny - 0.72) / 0.28;
          r = 76 - 22 * t + (nx < 0.45 ? 14 : 0);
          g = 80 - 22 * t + (nx < 0.45 ? 10 : 0);
          b = 88 - 20 * t;
        }

        final i = (y * w + x) * 4;
        buf[i] = r.round().clamp(0, 255);
        buf[i + 1] = g.round().clamp(0, 255);
        buf[i + 2] = b.round().clamp(0, 255);
        buf[i + 3] = 255;
      }
    }
    _baseScene = buf;
    return buf;
  }

  static Future<ui.Image> getSample({
    required CameraProfile camera,
    required FilmProfile film,
  }) async {
    final key = '${camera.id}|${film.id}';
    final existing = _cache[key];
    if (existing != null) return existing;

    final recipe = CaptureConfiguration(
      camera: camera,
      film: film,
      frame: const FrameSettings(),
      aspect: camera.recommendedAspect,
    ).toRecipe();
    final lut = ColorPipeline(film, recipe).bake(13);
    final src = _referenceScene();
    final out = Uint8List(src.length);
    final rgb = [0.0, 0.0, 0.0];

    for (var i = 0; i < src.length; i += 4) {
      lut.sample(src[i] / 255.0, src[i + 1] / 255.0, src[i + 2] / 255.0, rgb);
      out[i] = (rgb[0] * 255).round().clamp(0, 255);
      out[i + 1] = (rgb[1] * 255).round().clamp(0, 255);
      out[i + 2] = (rgb[2] * 255).round().clamp(0, 255);
      out[i + 3] = 255;
    }

    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(out, w, h, ui.PixelFormat.rgba8888, c.complete);
    final img = await c.future;
    _cache[key] = img;
    return img;
  }
}

/// Displays the live LUT-graded reference thumbnail for a `(camera, film)` pair.
class FilmSampleThumbnail extends StatefulWidget {
  final CameraProfile camera;
  final FilmProfile film;
  final double width;
  final double height;
  final BorderRadius borderRadius;

  const FilmSampleThumbnail({
    super.key,
    required this.camera,
    required this.film,
    this.width = 96,
    this.height = 68,
    this.borderRadius = const BorderRadius.all(Radius.circular(6)),
  });

  @override
  State<FilmSampleThumbnail> createState() => _FilmSampleThumbnailState();
}

class _FilmSampleThumbnailState extends State<FilmSampleThumbnail> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant FilmSampleThumbnail old) {
    super.didUpdateWidget(old);
    if (old.camera.id != widget.camera.id || old.film.id != widget.film.id) {
      _load();
    }
  }

  Future<void> _load() async {
    final img = await FilmSampleCache.getSample(
      camera: widget.camera,
      film: widget.film,
    );
    if (mounted) setState(() => _image = img);
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: Container(
        width: widget.width,
        height: widget.height,
        color: StillColors.graphite,
        child: _image == null
            ? const SizedBox.shrink()
            : RawImage(image: _image, fit: BoxFit.cover),
      ),
    );
  }
}
