import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/camera/capture_controller.dart';
import '../../core/film/profile_catalog.dart';
import '../../core/film/recipe.dart';
import '../../core/frame/frame_settings.dart';
import '../../core/metadata/capture_metadata.dart';
import '../../core/storage/film_roll_store.dart';
import '../../core/storage/settings_store.dart';
import '../theme/still_theme.dart';
import 'frame_studio_screen.dart';

/// Integrated **Film Roll** gallery.
class FilmRollScreen extends StatefulWidget {
  final CameraController controller;
  const FilmRollScreen({super.key, required this.controller});

  @override
  State<FilmRollScreen> createState() => _FilmRollScreenState();
}

class _FilmRollScreenState extends State<FilmRollScreen> {
  String? _filterProfileId;
  bool _favouritesOnly = false;

  @override
  Widget build(BuildContext context) {
    final store = widget.controller.filmRollStore;
    final settings = widget.controller.settingsStore.settings;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Film Roll'),
        actions: [
          IconButton(
            tooltip: 'Favourites only',
            icon: Icon(
              _favouritesOnly ? Icons.star : Icons.star_border,
              color: _favouritesOnly ? StillColors.amber : StillColors.ivory,
            ),
            onPressed: () => setState(() => _favouritesOnly = !_favouritesOnly),
          ),
          PopupMenuButton<String?>(
            icon: Icon(
              Icons.filter_list,
              color: _filterProfileId != null
                  ? StillColors.amber
                  : StillColors.ivory,
            ),
            color: StillColors.graphite,
            onSelected: (v) => setState(() => _filterProfileId = v),
            itemBuilder: (_) => [
              const PopupMenuItem<String?>(
                value: null,
                child: Text('All Film Profiles'),
              ),
              ...ProfileCatalog.all.map(
                (p) => PopupMenuItem<String?>(
                  value: p.id,
                  child: Text(p.name),
                ),
              ),
            ],
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final items = store.filtered(
            recipeBaseProfileId: _filterProfileId,
            favouritesOnly: _favouritesOnly,
          );
          final rollLimit = settings.virtualRoll.limit;

          return Column(
            children: [
              if (rollLimit != null)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  color: StillColors.graphite,
                  child: Row(
                    children: [
                      Text(
                        'ROLL #${store.currentRollNumber.toString().padLeft(2, '0')}  ·  '
                        'EXP ${store.currentRollExposures}/$rollLimit',
                        style: StillText.monoSmall
                            .copyWith(color: StillColors.amber),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => store.loadNewRoll(),
                        child: const Text('LOAD NEW ROLL',
                            style: StillText.monoSmall),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.camera_roll_outlined,
                                size: 42, color: StillColors.dimSilver),
                            const SizedBox(height: 12),
                            Text(
                              _favouritesOnly || _filterProfileId != null
                                  ? 'No matching photographs'
                                  : 'Your Film Roll is empty',
                              style: StillText.editorialTitle
                                  .copyWith(color: StillColors.mutedSilver),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Photographs captured with STILL. appear here.',
                              style: StillText.monoSmall,
                            ),
                          ],
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.all(6),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 4,
                          mainAxisSpacing: 4,
                        ),
                        itemCount: items.length,
                        itemBuilder: (ctx, idx) {
                          final entry = items[idx];
                          final thumb = entry.thumbnailPath != null &&
                                  File(entry.thumbnailPath!).existsSync()
                              ? entry.thumbnailPath!
                              : entry.displayPath;
                          return GestureDetector(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => PhotoDetailScreen(
                                  controller: widget.controller,
                                  entry: entry,
                                ),
                              ),
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.file(
                                  File(thumb),
                                  fit: BoxFit.cover,
                                  cacheWidth: 360,
                                ),
                                if (entry.favourite)
                                  const Positioned(
                                    top: 4,
                                    right: 4,
                                    child: Icon(Icons.star,
                                        size: 14, color: StillColors.amber),
                                  ),
                                if (entry.hasRaw)
                                  Positioned(
                                    bottom: 4,
                                    left: 4,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 4, vertical: 1),
                                      color: StillColors.matteBlack
                                          .withValues(alpha: 0.72),
                                      child: const Text('RAW',
                                          style: TextStyle(
                                              color: StillColors.amber,
                                              fontSize: 9,
                                              fontFamily: StillText.mono)),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Full-screen detail view with before/after comparison, EXIF readout,
/// non-destructive recipe & frame reprocessing, library export, and sharing.
class PhotoDetailScreen extends StatefulWidget {
  final CameraController controller;
  final FilmPhotoEntry entry;

  const PhotoDetailScreen({
    super.key,
    required this.controller,
    required this.entry,
  });

  @override
  State<PhotoDetailScreen> createState() => _PhotoDetailScreenState();
}

class _PhotoDetailScreenState extends State<PhotoDetailScreen> {
  late FilmPhotoEntry _entry;
  bool _compareOriginal = false;
  bool _reprocessing = false;

  @override
  void initState() {
    super.initState();
    _entry = widget.entry;
  }

  @override
  Widget build(BuildContext context) {
    final displayFile = _compareOriginal && _entry.hasOriginal
        ? File(_entry.originalPath)
        : File(_entry.displayPath);

    return Scaffold(
      appBar: AppBar(
        title: Text(_entry.recipe.name, style: StillText.editorialTitle),
        actions: [
          IconButton(
            tooltip: 'Favourite',
            icon: Icon(
              _entry.favourite ? Icons.star : Icons.star_border,
              color: _entry.favourite ? StillColors.amber : StillColors.ivory,
            ),
            onPressed: () async {
              await widget.controller.filmRollStore.toggleFavourite(_entry.id);
              setState(
                  () => _entry = _entry.copyWith(favourite: !_entry.favourite));
            },
          ),
          IconButton(
            tooltip: 'Save to Photos',
            icon: const Icon(Icons.save_alt, color: StillColors.ivory),
            onPressed: _saveToLibrary,
          ),
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.ios_share, color: StillColors.ivory),
            onPressed: _share,
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline, color: StillColors.danger),
            onPressed: _confirmDelete,
          ),
        ],
      ),
      body: Column(
        children: [
          // Photo viewport (tap-and-hold or toggle for before/after)
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: Center(
                    child: Image.file(
                      displayFile,
                      key: ValueKey(displayFile.path),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                if (_entry.hasOriginal)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _compareOriginal = !_compareOriginal),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: StillColors.matteBlack.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: _compareOriginal
                                ? StillColors.amber
                                : StillColors.graphiteLight,
                          ),
                        ),
                        child: Text(
                          _compareOriginal ? 'ORIGINAL' : 'BEFORE / AFTER',
                          style: StillText.monoSmall.copyWith(
                            color: _compareOriginal
                                ? StillColors.amber
                                : StillColors.ivory,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_reprocessing)
                  Container(
                    color: StillColors.matteBlack.withValues(alpha: 0.7),
                    child: const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: StillColors.amber),
                          SizedBox(height: 12),
                          Text('REPROCESSING AT FULL RESOLUTION…',
                              style: StillText.monoSmall),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Metadata & non-destructive actions footer
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            decoration: const BoxDecoration(
              color: StillColors.graphite,
              border:
                  Border(top: BorderSide(color: StillColors.graphiteLight, width: 0.8)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      MetaFormat.longDate(_entry.capturedAt),
                      style: StillText.telemetry,
                    ),
                    const Spacer(),
                    Text(
                      '${_entry.width}×${_entry.height}${_entry.hasRaw ? ' · DNG' : ''}',
                      style: StillText.monoSmall
                          .copyWith(color: StillColors.amber),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  MetaFormat.exposureLine(_entry.metadata).isEmpty
                      ? _entry.metadata.model
                      : '${MetaFormat.exposureLine(_entry.metadata)}  ·  ${_entry.metadata.model}',
                  style: StillText.monoSmall,
                ),
                if (_entry.rawFallbackReason != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'RAW fallback: ${_entry.rawFallbackReason}',
                      style: StillText.monoSmall
                          .copyWith(color: StillColors.dimSilver, fontSize: 10),
                    ),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed:
                            _entry.hasOriginal && !_reprocessing ? _changeRecipe : null,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: StillColors.ivory,
                          side: const BorderSide(color: StillColors.graphiteLight),
                        ),
                        child: const Text('CHANGE RECIPE',
                            style: StillText.monoSmall),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed:
                            _entry.hasOriginal && !_reprocessing ? _changeFrame : null,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: StillColors.amber,
                          side: BorderSide(
                              color: StillColors.amber.withValues(alpha: 0.7)),
                        ),
                        child: Text('EDIT BORDER',
                            style: StillText.monoSmall
                                .copyWith(color: StillColors.amber)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _changeRecipe() async {
    final picked = await showModalBottomSheet<FilmRecipe>(
      context: context,
      builder: (ctx) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Reprocess with Film Recipe',
              style: StillText.editorialTitle),
          const SizedBox(height: 12),
          ...widget.controller.recipeStore.allRecipes.map(
            (r) => ListTile(
              title: Text(r.name,
                  style: const TextStyle(color: StillColors.ivory)),
              subtitle: Text(r.profile.collection, style: StillText.monoSmall),
              onTap: () => Navigator.pop(ctx, r),
            ),
          ),
        ],
      ),
    );
    if (picked == null) return;
    setState(() => _reprocessing = true);
    try {
      final updated =
          await widget.controller.reprocessEntry(_entry, newRecipe: picked);
      if (mounted) {
        setState(() {
          _entry = updated;
          _compareOriginal = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Reprocess failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _reprocessing = false);
    }
  }

  Future<void> _changeFrame() async {
    final nextFrame = await Navigator.of(context).push<FrameSettings>(
      MaterialPageRoute(
        builder: (_) => FrameStudioScreen(
          initial: _entry.frameSettings,
          sampleMeta: _entry.metadata,
          recipeName: _entry.recipe.name,
          frameNumber: _entry.frameNumber,
        ),
      ),
    );
    if (nextFrame == null) return;
    setState(() => _reprocessing = true);
    try {
      final updated =
          await widget.controller.reprocessEntry(_entry, newFrame: nextFrame);
      if (mounted) {
        setState(() {
          _entry = updated;
          _compareOriginal = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Border update failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _reprocessing = false);
    }
  }

  Future<void> _saveToLibrary() async {
    final ok = await widget.controller.bridge.saveToLibrary(
      path: _entry.displayPath,
      mime: 'image/jpeg',
      rawDngPath: _entry.rawPath,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok
              ? 'Saved to system photo library.'
              : 'Could not save to photo library — check permissions.'),
        ),
      );
    }
  }

  Future<void> _share() async {
    final files = <XFile>[XFile(_entry.displayPath)];
    if (_entry.hasRaw) files.add(XFile(_entry.rawPath!));
    await SharePlus.instance.share(ShareParams(files: files));
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Photograph?'),
        content: const Text(
            'This removes the photograph and its retained original from STILL.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete',
                style: TextStyle(color: StillColors.danger)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.filmRollStore.deleteEntry(_entry.id);
      if (mounted) Navigator.of(context).pop();
    }
  }
}
