import 'package:flutter/material.dart';
import '../../core/camera/capture_controller.dart';
import '../../core/lenses/lens_profile.dart';
import '../../core/lenses/optical_settings.dart';
import '../widgets/film_sample_preview.dart';
import '../theme/still_theme.dart';

class LensLibrarySheet extends StatefulWidget {
  final CameraController controller;
  const LensLibrarySheet({super.key, required this.controller});
  @override
  State<LensLibrarySheet> createState() => _LensLibraryState();
}

class _LensLibraryState extends State<LensLibrarySheet> {
  bool creative = false, busy = false;
  String query = '';
  LensFamily? family;
  CameraController get c => widget.controller;
  @override
  Widget build(BuildContext context) {
    final lenses =
        (creative
                ? LensCatalog.creative
                : LensCatalog.all.where((l) => l.compatible(c.activeCamera)))
            .where(
              (l) =>
                  (family == null || l.family == family) &&
                  l.name.toLowerCase().contains(query.toLowerCase()),
            )
            .toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .88,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'LENS LIBRARY',
                      style: TextStyle(color: StillColors.amber),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => creative = !creative),
                    child: Text(
                      creative ? 'Creative optics' : 'Authentic mounts',
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                '${c.activeCamera.modelName} · ${LensCatalog.mountFor(c.activeCamera)}\n${c.activeLens?.label ?? 'No camera'} · ${c.zoom.toStringAsFixed(2)}× physical-device zoom',
                style: StillText.monoSmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                decoration: const InputDecoration(hintText: 'Search lenses'),
                onChanged: (v) => setState(() => query = v),
              ),
            ),
            SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: family == null,
                    onSelected: (_) => setState(() => family = null),
                  ),
                  ...LensFamily.values.map(
                    (f) => Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text(LensCatalog.label(f)),
                        selected: family == f,
                        onSelected: (_) => setState(() => family = f),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!creative && c.referenceLens.maxFocal > c.referenceLens.focal)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Text('Zoom lens'),
                    Expanded(
                      child: Slider(
                        min: c.referenceLens.focal,
                        max: c.referenceLens.maxFocal,
                        value:
                            (c.activeRecipe.optics.equivalent > 0
                                    ? c.referenceLens.focal *
                                          c.activeRecipe.optics.equivalent /
                                          c.referenceLens.equivalent(
                                            c.activeCamera,
                                            c.activeRecipe.aspect,
                                          )
                                    : c.referenceLens.focal)
                                .clamp(
                                  c.referenceLens.focal,
                                  c.referenceLens.maxFocal,
                                ),
                        onChanged: busy
                            ? null
                            : (v) => _select(c.referenceLens, focal: v),
                      ),
                    ),
                  ],
                ),
              ),
            if (!creative)
              ExpansionTile(
                title: const Text('Focal-length presets'),
                subtitle: const Text(
                  'Reference focal length · unavailable framing is disabled',
                ),
                children: [
                  Wrap(
                    spacing: 6,
                    children: LensCatalog.focalPresets.map((mm) {
                      final lens = c.referenceLens;
                      final target = lens.equivalent(
                        c.activeCamera,
                        c.activeRecipe.aspect,
                        mm.toDouble(),
                      );
                      final enabled = FramingPlan.options(
                        c.capabilities?.cameras ?? [],
                        target,
                        c.activeRecipe.aspect,
                      ).isNotEmpty;
                      return ActionChip(
                        label: Text('${mm}mm'),
                        onPressed: !enabled || busy
                            ? null
                            : () => _select(lens, focal: mm.toDouble()),
                      );
                    }).toList(),
                  ),
                ],
              ),
            Expanded(
              child: ListView.builder(
                itemCount: lenses.length,
                itemBuilder: (context, i) {
                  final lens = lenses[i];
                  final plans = lens.creative
                      ? null
                      : FramingPlan.options(
                          c.capabilities?.cameras ?? [],
                          lens.equivalent(
                            c.activeCamera,
                            c.activeRecipe.aspect,
                          ),
                          c.activeRecipe.aspect,
                        );
                  final available = lens.creative || plans!.isNotEmpty;
                  final recipe = c.activeRecipe.copyWith(
                    optics: OpticalSettings(
                      lensId: lens.id,
                      family: lens.family.name,
                      strength: lens.creative ? .65 : 0,
                    ),
                  );
                  return ListTile(
                    enabled: available && !busy,
                    leading: FilmSampleThumbnail(
                      camera: c.activeCamera,
                      film: c.activeFilm,
                      recipe: recipe,
                      width: 76,
                      height: 54,
                    ),
                    title: Text(lens.name),
                    subtitle: Text(
                      '${lens.compatibility(c.activeCamera)}\n${lens.description}${lens.creative ? '' : '\n${lens.equivalent(c.activeCamera, c.activeRecipe.aspect).round()}mm equivalent · ${available ? '${plans!.first.effectiveMegapixels.toStringAsFixed(1)} MP estimated' : 'Unavailable on detected hardware'}'}',
                    ),
                    trailing: c.activeRecipe.optics.lensId == lens.id
                        ? const Icon(Icons.check, color: StillColors.amber)
                        : null,
                    onTap: () => _select(lens),
                  );
                },
              ),
            ),
            if (c.usesCreativePreview)
              ExpansionTile(
                title: const Text('Effect & manual focus region'),
                children: [
                  _slider(
                    'Strength',
                    c.activeRecipe.optics.strength,
                    (v) => c.activeRecipe.optics.copyWith(strength: v),
                  ),
                  _slider(
                    'Horizontal centre',
                    c.activeRecipe.optics.focusX,
                    (v) => c.activeRecipe.optics.copyWith(focusX: v),
                  ),
                  _slider(
                    'Vertical centre',
                    c.activeRecipe.optics.focusY,
                    (v) => c.activeRecipe.optics.copyWith(focusY: v),
                  ),
                  _slider(
                    'Sharp-region size',
                    c.activeRecipe.optics.focusRadius,
                    (v) => c.activeRecipe.optics.copyWith(
                      focusRadius: v.clamp(.05, 1),
                    ),
                  ),
                  _slider(
                    'Band angle',
                    c.activeRecipe.optics.angle / 3.14 + .5,
                    (v) =>
                        c.activeRecipe.optics.copyWith(angle: (v - .5) * 3.14),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _slider(
    String label,
    double value,
    OpticalSettings Function(double) change,
  ) => Row(
    children: [
      SizedBox(width: 130, child: Text(label)),
      Expanded(
        child: Slider(
          value: value.clamp(0, 1),
          onChanged: (v) {
            c.updateActiveRecipe(c.activeRecipe.copyWith(optics: change(v)));
            setState(() {});
          },
        ),
      ),
    ],
  );
  Future<void> _select(LensProfile lens, {double? focal}) async {
    setState(() => busy = true);
    await c.selectReferenceLens(lens, focal: focal);
    if (mounted) setState(() => busy = false);
  }
}
