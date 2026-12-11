import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../widgets/film_sample_preview.dart';

import '../../core/camera_profiles/frame_preset.dart';
import '../../core/frame/frame_renderer.dart';
import '../../core/frame/frame_settings.dart';
import '../../core/metadata/capture_metadata.dart';
import '../theme/still_theme.dart';

/// Interactive studio for customising all 6 STILL. signature borders and
/// quartz date-back stamps. Returns the updated [FrameSettings].
class FrameStudioScreen extends StatefulWidget {
  final FrameSettings initial;
  final CaptureMetadata sampleMeta;
  final String recipeName;
  final int frameNumber;

  const FrameStudioScreen({
    super.key,
    required this.initial,
    required this.sampleMeta,
    required this.recipeName,
    this.frameNumber = 1,
  });

  @override
  State<FrameStudioScreen> createState() => _FrameStudioScreenState();
}

class _FrameStudioScreenState extends State<FrameStudioScreen> {
  late FrameSettings _s;
  ui.Image? _photo;
  late final TextEditingController _sigCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _captionCtrl;

  @override
  void initState() {
    super.initState();
    _s = widget.initial;
    _loadPhoto();
    _sigCtrl = TextEditingController(text: _s.signature);
    _titleCtrl = TextEditingController(text: _s.title);
    _captionCtrl = TextEditingController(text: _s.caption);
  }

  Future<void> _loadPhoto() async {
    final data = await rootBundle.load(FilmSampleCache.asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    codec.dispose();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    setState(() => _photo = frame.image);
  }

  @override
  void dispose() {
    _photo?.dispose();
    _sigCtrl.dispose();
    _titleCtrl.dispose();
    _captionCtrl.dispose();
    super.dispose();
  }

  void _update(FrameSettings next) => setState(() => _s = next);

  @override
  Widget build(BuildContext context) {
    final showStampControls =
        _s.style == FrameStyle.analogueDateBack || _s.stamp.enabled;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Borders & Date Back'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_s),
            child: const Text(
              'APPLY',
              style: TextStyle(
                color: StillColors.amber,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Live scaled frame preview rendered by the exact FrameRenderer
          Container(
            height: 230,
            width: double.infinity,
            color: const Color(0xFF0A0A09),
            padding: const EdgeInsets.all(14),
            child: Center(
              child: AspectRatio(
                aspectRatio: _previewAspect(),
                child: CustomPaint(
                  painter: _FramePreviewPainter(
                    photo: _photo,
                    settings: _s,
                    metadata: widget.sampleMeta,
                    recipeName: widget.recipeName,
                    frameNumber: widget.frameNumber,
                  ),
                ),
              ),
            ),
          ),

          // Camera-aware quick presets strip
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: FramePreset.all.map((preset) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    label: Text(
                      preset.name,
                      style: StillText.monoSmall.copyWith(
                        color: StillColors.ivory,
                        fontSize: 10.5,
                      ),
                    ),
                    backgroundColor: StillColors.graphite,
                    side: const BorderSide(color: StillColors.graphiteLight),
                    onPressed: () => _update(
                      preset.settings.copyWith(
                        signature: _s.signature,
                        styleLabel: _s.styleLabel,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          // Style selector strip
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: FrameStyle.values.map((st) {
                final active = _s.style == st;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      st.label,
                      style: StillText.monoSmall.copyWith(
                        color: active
                            ? StillColors.matteBlack
                            : StillColors.ivory,
                        fontSize: 11,
                      ),
                    ),
                    selected: active,
                    selectedColor: StillColors.amber,
                    backgroundColor: StillColors.graphite,
                    side: BorderSide(
                      color: active
                          ? StillColors.amber
                          : StillColors.graphiteLight,
                    ),
                    onSelected: (_) => _update(
                      _s.copyWith(
                        style: st,
                        stamp: st == FrameStyle.analogueDateBack
                            ? _s.stamp.copyWith(enabled: true)
                            : _s.stamp,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(height: 1),

          // Customisation controls
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (_s.style != FrameStyle.clean &&
                    _s.style != FrameStyle.analogueDateBack) ...[
                  _section('TYPOGRAPHY & TEXT'),
                  _textField(
                    'Signature / Brand',
                    _sigCtrl,
                    (v) => _update(_s.copyWith(signature: v)),
                  ),
                  if (_s.style == FrameStyle.editorial)
                    _textField(
                      'Image Title',
                      _titleCtrl,
                      (v) => _update(_s.copyWith(title: v)),
                    ),
                  if (_s.style == FrameStyle.editorial ||
                      _s.style == FrameStyle.instantPrint)
                    _textField(
                      'Caption',
                      _captionCtrl,
                      (v) => _update(_s.copyWith(caption: v)),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('Font', style: StillText.monoSmall),
                      const Spacer(),
                      ...FrameFont.values.map((f) {
                        final active = _s.font == f;
                        return Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ChoiceChip(
                            label: Text(
                              f.name.toUpperCase(),
                              style: StillText.monoSmall.copyWith(
                                color: active
                                    ? StillColors.matteBlack
                                    : StillColors.ivory,
                                fontSize: 10.5,
                              ),
                            ),
                            selected: active,
                            selectedColor: StillColors.amber,
                            backgroundColor: StillColors.graphite,
                            onSelected: (_) => _update(_s.copyWith(font: f)),
                          ),
                        );
                      }),
                    ],
                  ),
                  _slider(
                    'Border Size',
                    _s.borderScale,
                    0.5,
                    1.8,
                    (v) => _update(_s.copyWith(borderScale: v)),
                  ),
                  _slider(
                    'Text Scale',
                    _s.textScale,
                    0.7,
                    1.6,
                    (v) => _update(_s.copyWith(textScale: v)),
                  ),
                  _slider(
                    'Spacing',
                    _s.spacing,
                    0.6,
                    1.8,
                    (v) => _update(_s.copyWith(spacing: v)),
                  ),
                  _colorRow(
                    'Border Tone',
                    const [
                      null,
                      0xFFF8F7F4,
                      0xFFEAE6DC,
                      0xFFF2ECE0,
                      0xFF121210,
                      0xFF242422,
                    ],
                    _s.backgroundColor,
                    (c) => _update(_s.copyWith(backgroundColor: c)),
                  ),
                  const SizedBox(height: 8),
                  _section('DISPLAYED METADATA'),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Camera Style Badge',
                      style: TextStyle(fontSize: 14),
                    ),
                    subtitle: const Text(
                      'Identifies the simulated style (never fakes EXIF device)',
                      style: StillText.monoSmall,
                    ),
                    value: _s.showStyleLabel,
                    onChanged: (v) => _update(_s.copyWith(showStyleLabel: v)),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Capture Date',
                      style: TextStyle(fontSize: 14),
                    ),
                    value: _s.showDate,
                    onChanged: (v) => _update(_s.copyWith(showDate: v)),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Exposure & Lens Data',
                      style: TextStyle(fontSize: 14),
                    ),
                    subtitle: const Text(
                      'Actual hardware metadata only',
                      style: StillText.monoSmall,
                    ),
                    value: _s.showExposure,
                    onChanged: (v) => _update(_s.copyWith(showExposure: v)),
                  ),
                  if (_s.style == FrameStyle.contactSheet ||
                      _s.style == FrameStyle.editorial)
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Film Recipe Name',
                        style: TextStyle(fontSize: 14),
                      ),
                      value: _s.showRecipe,
                      onChanged: (v) => _update(_s.copyWith(showRecipe: v)),
                    ),
                  if (_s.style == FrameStyle.contactSheet)
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Film-Strip Sprocket Edge',
                        style: TextStyle(fontSize: 14),
                      ),
                      value: _s.filmEdge,
                      onChanged: (v) => _update(_s.copyWith(filmEdge: v)),
                    ),
                  const Divider(height: 24),
                ],

                // Quartz Date Back toggle & controls
                _section('ANALOGUE DATE BACK'),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Imprint Quartz Date Stamp',
                    style: TextStyle(fontSize: 14),
                  ),
                  value: showStampControls,
                  onChanged: (v) => _update(
                    _s.copyWith(stamp: _s.stamp.copyWith(enabled: v)),
                  ),
                ),
                if (showStampControls) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: StampFormat.values.map((f) {
                      final active = _s.stamp.format == f;
                      return ChoiceChip(
                        label: Text(
                          f.example,
                          style: StillText.monoSmall.copyWith(
                            color: active
                                ? StillColors.matteBlack
                                : StillColors.ivory,
                          ),
                        ),
                        selected: active,
                        selectedColor: StillColors.amber,
                        backgroundColor: StillColors.graphite,
                        onSelected: (_) => _update(
                          _s.copyWith(stamp: _s.stamp.copyWith(format: f)),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: StampCorner.values.map((c) {
                      final active = _s.stamp.corner == c;
                      return ChoiceChip(
                        label: Text(
                          c.name.toUpperCase(),
                          style: StillText.monoSmall.copyWith(
                            color: active
                                ? StillColors.matteBlack
                                : StillColors.ivory,
                            fontSize: 10,
                          ),
                        ),
                        selected: active,
                        selectedColor: StillColors.amber,
                        backgroundColor: StillColors.graphite,
                        onSelected: (_) => _update(
                          _s.copyWith(stamp: _s.stamp.copyWith(corner: c)),
                        ),
                      );
                    }).toList(),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Include Time (HH:MM)',
                      style: TextStyle(fontSize: 14),
                    ),
                    value: _s.stamp.withTime,
                    onChanged: (v) => _update(
                      _s.copyWith(stamp: _s.stamp.copyWith(withTime: v)),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Vintage Two-Digit Year',
                      style: TextStyle(fontSize: 14),
                    ),
                    value: _s.stamp.twoDigitYear,
                    onChanged: (v) => _update(
                      _s.copyWith(stamp: _s.stamp.copyWith(twoDigitYear: v)),
                    ),
                  ),
                  _slider(
                    'Opacity',
                    _s.stamp.opacity,
                    0.2,
                    1.0,
                    (v) => _update(
                      _s.copyWith(stamp: _s.stamp.copyWith(opacity: v)),
                    ),
                  ),
                  _slider(
                    'Glow',
                    _s.stamp.glow,
                    0.0,
                    1.0,
                    (v) =>
                        _update(_s.copyWith(stamp: _s.stamp.copyWith(glow: v))),
                  ),
                  _colorRow(
                    'LED Tint',
                    const [0xFFFF8A1F, 0xFFFF5722, 0xFFFFB74D, 0xFFEAE6DC],
                    _s.stamp.color,
                    (c) => _update(
                      _s.copyWith(
                        stamp: _s.stamp.copyWith(color: c ?? 0xFFFF8A1F),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  double _previewAspect() {
    final layout = FrameLayout.compute(
      photoWidth: 960,
      photoHeight: 640,
      settings: _s,
    );
    return layout.outputWidth / layout.outputHeight;
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 8, top: 4),
    child: Text(
      title,
      style: StillText.monoSmall.copyWith(
        color: StillColors.amber,
        letterSpacing: 1.4,
        fontSize: 10.5,
      ),
    ),
  );

  Widget _textField(
    String label,
    TextEditingController ctrl,
    ValueChanged<String> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: ctrl,
        onChanged: onChanged,
        style: const TextStyle(color: StillColors.ivory, fontSize: 14),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: StillText.monoSmall,
          isDense: true,
          filled: true,
          fillColor: StillColors.graphite,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: StillColors.graphiteLight),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: StillColors.graphiteLight),
          ),
        ),
      ),
    );
  }

  Widget _slider(
    String label,
    double val,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(width: 92, child: Text(label, style: StillText.monoSmall)),
        Expanded(
          child: Slider(
            value: val.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 38,
          child: Text(
            val.toStringAsFixed(2),
            textAlign: TextAlign.right,
            style: StillText.monoSmall,
          ),
        ),
      ],
    );
  }

  Widget _colorRow(
    String label,
    List<int?> colors,
    int? current,
    ValueChanged<int?> onPick,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(width: 92, child: Text(label, style: StillText.monoSmall)),
          ...colors.map((c) {
            final selected = c == current;
            return GestureDetector(
              onTap: () => onPick(c),
              child: Container(
                width: 26,
                height: 26,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: c == null ? StillColors.graphite : Color(c),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? StillColors.amber
                        : StillColors.graphiteLight,
                    width: selected ? 2.2 : 1,
                  ),
                ),
                child: c == null
                    ? const Center(
                        child: Text(
                          'A',
                          style: TextStyle(
                            fontSize: 10,
                            color: StillColors.mutedSilver,
                          ),
                        ),
                      )
                    : null,
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _FramePreviewPainter extends CustomPainter {
  final ui.Image? photo;
  final FrameSettings settings;
  final CaptureMetadata metadata;
  final String recipeName;
  final int frameNumber;

  const _FramePreviewPainter({
    required this.photo,
    required this.settings,
    required this.metadata,
    required this.recipeName,
    required this.frameNumber,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final layout = FrameLayout.compute(
      photoWidth: 960,
      photoHeight: 640,
      settings: settings,
    );
    final sx = size.width / layout.outputWidth;
    final sy = size.height / layout.outputHeight;
    canvas.save();
    canvas.scale(sx, sy);

    // Draw frame & typography
    FrameRenderer.paintFrame(
      canvas: canvas,
      layout: layout,
      photoImage: photo,
      settings: settings,
      metadata: metadata,
      recipeName: recipeName,
      frameNumber: frameNumber,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FramePreviewPainter old) =>
      old.photo != photo ||
      old.settings != settings ||
      old.recipeName != recipeName;
}
