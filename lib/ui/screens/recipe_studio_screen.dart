import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/camera/capture_controller.dart';
import '../../core/film/aspect.dart';
import '../../core/film/profile_catalog.dart';
import '../../core/film/recipe.dart';
import '../../core/film/development.dart';
import '../../core/storage/recipe_store.dart';
import '../theme/still_theme.dart';
import '../widgets/film_sample_preview.dart';
import '../../core/camera_profiles/camera_catalog.dart';

/// Full Film Simulation & Custom Recipe Studio:
/// - Browse all 4 built-in collections (27 original profiles)
/// - Tune every recipe parameter with live preview updates
/// - Manage C1–C7 quick slots, import/export JSON recipes, import `.cube` LUTs
class RecipeStudioScreen extends StatefulWidget {
  final CameraController controller;
  const RecipeStudioScreen({super.key, required this.controller});

  @override
  State<RecipeStudioScreen> createState() => _RecipeStudioScreenState();
}

class _RecipeStudioScreenState extends State<RecipeStudioScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late FilmRecipe _draft;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _draft = widget.controller.activeRecipe;
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _applyDraft(FilmRecipe next) {
    setState(() => _draft = next);
    widget.controller.updateActiveRecipe(next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Film Recipes'),
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: StillColors.amber,
          labelColor: StillColors.amber,
          unselectedLabelColor: StillColors.mutedSilver,
          labelStyle: StillText.monoSmall.copyWith(fontWeight: FontWeight.w600),
          tabs: const [
            Tab(text: 'PROFILES'),
            Tab(text: 'RECIPE'),
            Tab(text: 'C1–C7 & LUTS'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _saveAsCustom,
            child: const Text(
              'SAVE',
              style: TextStyle(
                color: StillColors.amber,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildProfilesTab(),
          _buildRecipeEditorTab(),
          _buildSlotsAndLutsTab(),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- PROFILES
  Widget _buildProfilesTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        for (final col in ProfileCatalog.collections) ...[
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 8),
            child: Text(
              col.toUpperCase(),
              style: StillText.monoSmall.copyWith(
                color: StillColors.amber,
                letterSpacing: 1.6,
              ),
            ),
          ),
          ...ProfileCatalog.inCollection(col).map((p) {
            final selected = _draft.baseProfileId == p.id;
            return GestureDetector(
              onTap: () {
                final next = FilmRecipe.fromProfile(
                  p,
                  id: 'builtin_${p.id}',
                  name: p.name,
                  aspect: _draft.aspect,
                  frame: _draft.frame,
                );
                _applyDraft(next);
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: selected
                      ? StillColors.amber.withValues(alpha: 0.14)
                      : StillColors.graphite,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected
                        ? StillColors.amber
                        : StillColors.graphiteLight,
                    width: selected ? 1.2 : 0.7,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FilmSampleThumbnail(
                      camera: CameraCatalog.all.first,
                      film: p,
                      recipe: FilmRecipe.fromProfile(
                        p,
                        id: 'sample_${p.id}',
                        name: p.name,
                      ),
                      width: double.infinity,
                      height: 120,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          p.name,
                          style: TextStyle(
                            color: selected
                                ? StillColors.amber
                                : StillColors.ivory,
                            fontFamily: StillText.serif,
                            fontSize: 16,
                          ),
                        ),
                        const Spacer(),
                        if (p.mono)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: StillColors.mutedSilver,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'B&W',
                              style: StillText.monoSmall,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      p.description,
                      style: const TextStyle(
                        color: StillColors.mutedSilver,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      p.inspiredBy,
                      style: StillText.monoSmall.copyWith(
                        color: StillColors.dimSilver,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  // ----------------------------------------------------------- RECIPE EDITOR
  Widget _buildRecipeEditorTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        FilmSampleThumbnail(
          camera: CameraCatalog.all.first,
          film: _draft.profile,
          recipe: _draft,
          width: double.infinity,
          height: 200,
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'REAL PHOTO · Hold to compare original',
            style: StillText.monoSmall,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_draft.name, style: StillText.editorialTitle),
                  Text(
                    'Base: ${_draft.profile.name}',
                    style: StillText.monoSmall,
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () {
                final reset = FilmRecipe.fromProfile(
                  _draft.profile,
                  id: _draft.id,
                  name: _draft.name,
                  aspect: _draft.aspect,
                  frame: _draft.frame,
                );
                _applyDraft(reset);
              },
              child: const Text('RESET', style: StillText.monoSmall),
            ),
          ],
        ),
        const SizedBox(height: 12),

        ExpansionTile(
          title: const Text('Development'),
          subtitle: const Text('Rendering only · phone ISO is unchanged'),
          children: [
            Wrap(
              spacing: 6,
              children: Development.allowed(_draft.baseProfileId)
                  .map(
                    (id) => ChoiceChip(
                      label: Text(Development.labels[id]!),
                      selected: _draft.development == id,
                      onSelected: (_) =>
                          _applyDraft(_draft.copyWith(development: id)),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
        _group('TONE & COLOUR'),
        _slider(
          'Intensity',
          _draft.intensity * 100,
          0,
          100,
          (v) => _applyDraft(_draft.copyWith(intensity: v / 100)),
          suffix: '%',
        ),
        _slider(
          'Exposure',
          _draft.exposure,
          -2,
          2,
          (v) => _applyDraft(_draft.copyWith(exposure: v)),
          decimals: 1,
          suffix: ' EV',
        ),
        _slider(
          'Contrast',
          _draft.contrast * 100,
          -100,
          100,
          (v) => _applyDraft(_draft.copyWith(contrast: v / 100)),
        ),
        _slider(
          'Highlights',
          _draft.highlightTone * 100,
          -100,
          100,
          (v) => _applyDraft(_draft.copyWith(highlightTone: v / 100)),
        ),
        _slider(
          'Shadows',
          _draft.shadowTone * 100,
          -100,
          100,
          (v) => _applyDraft(_draft.copyWith(shadowTone: v / 100)),
        ),
        _slider(
          'Black Level',
          _draft.blackLevel,
          -100,
          100,
          (v) => _applyDraft(_draft.copyWith(blackLevel: v)),
        ),
        _slider(
          'Hi Softness',
          _draft.highlightSoftness,
          0,
          100,
          (v) => _applyDraft(_draft.copyWith(highlightSoftness: v)),
        ),
        _slider(
          'Saturation',
          _draft.saturation * 100,
          -100,
          100,
          (v) => _applyDraft(_draft.copyWith(saturation: v / 100)),
        ),

        _group('WHITE BALANCE SHIFT'),
        _slider(
          'Temperature',
          _draft.temperature,
          -100,
          100,
          (v) => _applyDraft(_draft.copyWith(temperature: v)),
        ),
        _slider(
          'Tint',
          _draft.tint,
          -100,
          100,
          (v) => _applyDraft(_draft.copyWith(tint: v)),
        ),
        _slider(
          'WB Shift A/B',
          _draft.wbShiftAB,
          -9,
          9,
          (v) => _applyDraft(_draft.copyWith(wbShiftAB: v.roundToDouble())),
        ),
        _slider(
          'WB Shift G/M',
          _draft.wbShiftGM,
          -9,
          9,
          (v) => _applyDraft(_draft.copyWith(wbShiftGM: v.roundToDouble())),
        ),

        _group('FILM TEXTURE & OPTICS'),
        _slider(
          'Grain',
          _draft.grain,
          0,
          100,
          (v) => _applyDraft(_draft.copyWith(grain: v)),
        ),
        _slider(
          'Grain Size',
          _draft.grainSize,
          0,
          100,
          (v) => _applyDraft(_draft.copyWith(grainSize: v)),
        ),
        _slider(
          'Halation',
          _draft.halation,
          0,
          100,
          (v) => _applyDraft(_draft.copyWith(halation: v)),
        ),
        _slider(
          'Bloom',
          _draft.bloom,
          0,
          100,
          (v) => _applyDraft(_draft.copyWith(bloom: v)),
        ),
        _slider(
          'Sharpness',
          _draft.sharpness,
          0,
          100,
          (v) => _applyDraft(_draft.copyWith(sharpness: v)),
        ),
        _slider(
          'Clarity',
          _draft.clarity,
          -100,
          100,
          (v) => _applyDraft(_draft.copyWith(clarity: v)),
        ),
        _slider(
          'Vignette',
          _draft.vignette,
          0,
          100,
          (v) => _applyDraft(_draft.copyWith(vignette: v)),
        ),

        _group('ASPECT RATIO'),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: AspectOption.values.map((a) {
            final active = _draft.aspect == a;
            return ChoiceChip(
              label: Text(
                '${a.label}  ${a.subtitle}',
                style: StillText.monoSmall.copyWith(
                  color: active ? StillColors.matteBlack : StillColors.ivory,
                  fontSize: 10.5,
                ),
              ),
              selected: active,
              selectedColor: StillColors.amber,
              backgroundColor: StillColors.graphite,
              onSelected: (_) => _applyDraft(_draft.copyWith(aspect: a)),
            );
          }).toList(),
        ),
      ],
    );
  }

  // --------------------------------------------------------- C1-C7 & LUTS
  Widget _buildSlotsAndLutsTab() {
    final store = widget.controller.recipeStore;
    final lutMgr = widget.controller.lutManager;

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _group('QUICK SLOTS C1 – C7'),
          ...RecipeStore.slotNames.map((slot) {
            final assigned = store.recipeForSlot(slot);
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                width: 38,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: StillColors.graphite,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: StillColors.amber.withValues(alpha: 0.6),
                  ),
                ),
                child: Text(
                  slot,
                  style: StillText.monoSmall.copyWith(
                    color: StillColors.amber,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              title: Text(
                assigned?.name ?? 'Empty',
                style: const TextStyle(color: StillColors.ivory, fontSize: 14),
              ),
              subtitle: assigned != null
                  ? Text(assigned.profile.name, style: StillText.monoSmall)
                  : null,
              trailing: TextButton(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final saved = await store.saveRecipe(_draft);
                  await store.assignSlot(slot, saved.id);
                  if (mounted) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text('Assigned "${saved.name}" to $slot'),
                      ),
                    );
                  }
                },
                child: const Text('SET CURRENT', style: StillText.monoSmall),
              ),
              onTap: assigned == null
                  ? null
                  : () {
                      _applyDraft(assigned);
                      Navigator.of(context).pop();
                    },
            );
          }),

          const Divider(height: 24),
          Row(
            children: [
              _group('CUSTOM RECIPES'),
              const Spacer(),
              TextButton(
                onPressed: _importRecipesJson,
                child: const Text('IMPORT', style: StillText.monoSmall),
              ),
              TextButton(
                onPressed: _exportAllCustomRecipes,
                child: const Text('EXPORT', style: StillText.monoSmall),
              ),
            ],
          ),
          if (store.customRecipes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No custom recipes saved yet. Tune a recipe and tap SAVE.',
                style: StillText.monoSmall,
              ),
            )
          else
            ...store.customRecipes.map(
              (r) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  r.name,
                  style: const TextStyle(color: StillColors.ivory),
                ),
                subtitle: Text(
                  '${r.profile.name} · ${r.aspect.label}',
                  style: StillText.monoSmall,
                ),
                onTap: () => _applyDraft(r),
                trailing: PopupMenuButton<String>(
                  color: StillColors.graphite,
                  onSelected: (act) async {
                    switch (act) {
                      case 'rename':
                        await _renameRecipeDialog(r);
                      case 'dup':
                        await store.duplicateRecipe(r);
                      case 'export':
                        await _shareRecipeJson([
                          r,
                        ], '${r.name}.stillrecipe.json');
                      case 'delete':
                        await store.deleteRecipe(r.id);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: Text('Rename')),
                    PopupMenuItem(value: 'dup', child: Text('Duplicate')),
                    PopupMenuItem(value: 'export', child: Text('Export JSON')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ),
            ),

          const Divider(height: 24),
          Row(
            children: [
              _group('LOCAL .CUBE LUTS'),
              const Spacer(),
              TextButton(
                onPressed: _importCubeLut,
                child: const Text(
                  '+ IMPORT .CUBE',
                  style: TextStyle(color: StillColors.amber, fontSize: 11.5),
                ),
              ),
            ],
          ),
          if (lutMgr.importedLuts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Import any standard 3D .cube LUT locally. Processed offline on-device.',
                style: StillText.monoSmall,
              ),
            )
          else
            ...lutMgr.importedLuts.map((lut) {
              final active = widget.controller.activeImportedLutId == lut.id;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  lut.name,
                  style: TextStyle(
                    color: active ? StillColors.amber : StillColors.ivory,
                  ),
                ),
                subtitle: Text(
                  '${lut.originalSize}³ LUT (normalised to 33³)',
                  style: StillText.monoSmall,
                ),
                trailing: IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    color: StillColors.mutedSilver,
                    size: 18,
                  ),
                  onPressed: () async {
                    if (active) {
                      await widget.controller.selectRecipe(
                        widget.controller.activeRecipe,
                      );
                    }
                    await lutMgr.deleteImportedLut(lut.id);
                    setState(() {});
                  },
                ),
                onTap: () async {
                  await widget.controller.selectRecipe(
                    _draft,
                    importedLutId: active ? null : lut.id,
                  );
                  setState(() {});
                },
              );
            }),
        ],
      ),
    );
  }

  Future<void> _saveAsCustom() async {
    final ctrl = TextEditingController(text: _draft.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Custom Recipe'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: StillColors.ivory),
          decoration: const InputDecoration(hintText: 'Recipe name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text(
              'Save',
              style: TextStyle(color: StillColors.amber),
            ),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final saved = await widget.controller.recipeStore.saveRecipe(
      _draft.copyWith(name: name),
    );
    await widget.controller.selectRecipe(saved);
    if (mounted) {
      setState(() => _draft = saved);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Saved recipe "$name"')));
    }
  }

  Future<void> _renameRecipeDialog(FilmRecipe r) async {
    final ctrl = TextEditingController(text: r.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Recipe'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text(
              'Rename',
              style: TextStyle(color: StillColors.amber),
            ),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await widget.controller.recipeStore.renameRecipe(r.id, name);
    }
  }

  Future<void> _importRecipesJson() async {
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    final path = res.firstOrNull?.path;
    if (path == null) return;
    try {
      final text = await File(path).readAsString();
      final list = await widget.controller.recipeStore.importRecipes(text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Imported ${list.length} recipe(s).')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Import error: $e')));
      }
    }
  }

  Future<void> _exportAllCustomRecipes() async {
    final list = widget.controller.recipeStore.customRecipes;
    if (list.isEmpty) {
      await _shareRecipeJson([_draft], '${_draft.name}.stillrecipe.json');
      return;
    }
    await _shareRecipeJson(list, 'still_recipes.json');
  }

  Future<void> _shareRecipeJson(
    List<FilmRecipe> recipes,
    String filename,
  ) async {
    final tmp = await getTemporaryDirectory();
    final safe = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final f = File('${tmp.path}/$safe');
    await f.writeAsString(widget.controller.recipeStore.exportRecipes(recipes));
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
  }

  Future<void> _importCubeLut() async {
    final res = await FilePicker.pickFiles(type: FileType.any);
    final path = res.firstOrNull?.path;
    if (path == null) return;
    try {
      final info = await widget.controller.lutManager.importCubeFile(path);
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Imported LUT "${info.name}"')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Invalid .cube LUT: $e')));
      }
    }
  }

  Widget _group(String title) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: Text(
      title,
      style: StillText.monoSmall.copyWith(
        color: StillColors.amber,
        letterSpacing: 1.5,
      ),
    ),
  );

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    int decimals = 0,
    String suffix = '',
  }) {
    return Row(
      children: [
        SizedBox(width: 96, child: Text(label, style: StillText.monoSmall)),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 48,
          child: Text(
            '${value.toStringAsFixed(decimals)}$suffix',
            textAlign: TextAlign.right,
            style: StillText.monoSmall,
          ),
        ),
      ],
    );
  }
}
