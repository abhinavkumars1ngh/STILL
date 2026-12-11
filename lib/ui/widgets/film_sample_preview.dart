import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/film/pixel_pipeline.dart';
import '../../core/film/recipe.dart';

import '../../core/camera_profiles/camera_profile.dart';
import '../../core/camera_profiles/capture_configuration.dart';
import '../../core/film/color_pipeline.dart';
import '../../core/film/film_profile.dart';
import '../../core/frame/frame_settings.dart';
import '../theme/still_theme.dart';

/// Offline photographic references processed with the capture colour/effect path.
class FilmSampleCache {
  FilmSampleCache._();

  static const asset = 'assets/samples/alpine_lake.jpg';
  static const int w = 480;
  static const int h = 320;
  static final Map<String, Future<Uint8List>> _sources = {};
  static final Map<String, Future<Uint8List>> _cache = {};

  static Future<Uint8List> _loadSource(String sampleAsset) async {
    final data = await rootBundle.load(sampleAsset);
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: w,
    );
    final frame = await codec.getNextFrame();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    paintImage(
      canvas: canvas,
      rect: Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      image: frame.image,
      fit: BoxFit.cover,
    );
    final picture = recorder.endRecording();
    final fitted = await picture.toImage(w, h);
    picture.dispose();
    final bytes = await fitted.toByteData(format: ui.ImageByteFormat.rawRgba);
    fitted.dispose();
    frame.image.dispose();
    codec.dispose();
    return bytes!.buffer.asUint8List();
  }

  static Future<ui.Image> getSample({
    required CameraProfile camera,
    required FilmProfile film,
    FilmRecipe? recipe,
    String sampleAsset = asset,
  }) async {
    final effective =
        recipe ??
        CaptureConfiguration(
          camera: camera,
          film: film,
          frame: const FrameSettings(),
          aspect: camera.recommendedAspect,
        ).toRecipe();
    final key = '$sampleAsset|${jsonEncode(effective.toJson())}';
    var pending = _cache[key];
    if (pending == null) {
      pending = _render(effective, sampleAsset);
      _cache[key] = pending;
      // Cache bytes, not image handles: widgets own/dispose their decoded image.
      if (_cache.length > 24) _cache.remove(_cache.keys.first);
    }
    late Uint8List pixels;
    try {
      pixels = await pending;
    } catch (_) {
      _cache.remove(key);
      rethrow;
    }
    final result = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      w,
      h,
      ui.PixelFormat.rgba8888,
      result.complete,
    );
    return result.future;
  }

  static Future<Uint8List> _render(
    FilmRecipe recipe,
    String sampleAsset,
  ) async {
    final source = await (_sources[sampleAsset] ??= _loadSource(sampleAsset));
    return Isolate.run(() {
      final lut = ColorPipeline(recipe.profile, recipe).bake(33);
      return runPixelJob(
        PixelJob.build(
          rgba: source,
          width: w,
          height: h,
          crop: (x: 0, y: 0, w: w, h: h),
          lut: lut,
          recipe: recipe,
        ),
      );
    });
  }
}

/// Displays the live LUT-graded reference thumbnail for a `(camera, film)` pair.
class FilmSampleThumbnail extends StatefulWidget {
  final CameraProfile camera;
  final FilmProfile film;
  final FilmRecipe? recipe;
  final String sampleAsset;
  final double width;
  final double height;
  final BorderRadius borderRadius;

  const FilmSampleThumbnail({
    super.key,
    required this.camera,
    required this.film,
    this.recipe,
    this.sampleAsset = FilmSampleCache.asset,
    this.width = 96,
    this.height = 68,
    this.borderRadius = const BorderRadius.all(Radius.circular(6)),
  });

  @override
  State<FilmSampleThumbnail> createState() => _FilmSampleThumbnailState();
}

class _FilmSampleThumbnailState extends State<FilmSampleThumbnail> {
  ui.Image? _image;
  int _generation = 0;
  bool _failed = false;
  bool _original = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant FilmSampleThumbnail old) {
    super.didUpdateWidget(old);
    if (old.camera.id != widget.camera.id ||
        old.film.id != widget.film.id ||
        old.recipe != widget.recipe ||
        old.sampleAsset != widget.sampleAsset) {
      _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    _image?.dispose();
    _image = null;
    _failed = false;
    try {
      final img = await FilmSampleCache.getSample(
        camera: widget.camera,
        film: widget.film,
        recipe: widget.recipe,
        sampleAsset: widget.sampleAsset,
      );
      if (!mounted || generation != _generation) {
        img.dispose();
        return;
      }
      setState(() => _image = img);
    } catch (_) {
      if (mounted && generation == _generation) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _generation++;
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Real photo preview. Hold to compare original.',
      child: GestureDetector(
        onLongPressStart: (_) => setState(() => _original = true),
        onLongPressEnd: (_) => setState(() => _original = false),
        onLongPressCancel: () => setState(() => _original = false),
        child: ClipRRect(
          borderRadius: widget.borderRadius,
          child: Container(
            width: widget.width,
            height: widget.height,
            color: StillColors.graphite,
            child: _original
                ? Image.asset(widget.sampleAsset, fit: BoxFit.cover)
                : _image != null
                ? RawImage(image: _image, fit: BoxFit.cover)
                : Center(
                    child: _failed
                        ? const Icon(
                            Icons.broken_image_outlined,
                            color: StillColors.mutedSilver,
                          )
                        : const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 1.5),
                          ),
                  ),
          ),
        ),
      ),
    );
  }
}
