import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/camera/capture_controller.dart';
import '../../core/camera_profiles/camera_catalog.dart';
import '../../core/camera_profiles/camera_manufacturer.dart';
import '../../core/camera_profiles/camera_profile.dart';
import '../../core/film/profile_catalog.dart';
import '../theme/still_theme.dart';
import '../widgets/camera_photo.dart';
import '../widgets/film_sample_preview.dart';

/// Photographic Heritage Camera Library — searchable, curated discovery across
/// 191 iconic cameras from 16 manufacturers and 13 photographic collections.
class CameraLibraryScreen extends StatefulWidget {
  final CameraController controller;
  final bool initialVideoOnly;
  const CameraLibraryScreen({
    super.key,
    required this.controller,
    this.initialVideoOnly = false,
  });

  @override
  State<CameraLibraryScreen> createState() => _CameraLibraryScreenState();
}

class _CameraLibraryScreenState extends State<CameraLibraryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  CameraManufacturer? _manufacturer;
  String? _collection;
  CameraCategory? _category;
  String? _formatFilter; // '135', '120', 'sheet4x5', 'instant', 'digital'
  bool? _videoFilter; // true = video-capable, false = stills-only, null = all
  bool _favouritesOnly = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    if (widget.initialVideoOnly) {
      _videoFilter = true;
      _collection = null;
    } else {
      _collection = 'The Icons';
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _clearAllFilters() {
    setState(() {
      _manufacturer = null;
      _collection = null;
      _category = null;
      _formatFilter = null;
      _videoFilter = null;
      _favouritesOnly = false;
      _query = '';
      _searchCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(
        [widget.controller, widget.controller.settingsStore],
      ),
      builder: (context, _) {
        final favs =
            widget.controller.settingsStore.settings.favoriteCameraIds.toSet();
        final activeId = widget.controller.activeCamera.id;
        final cameras = CameraCatalog.search(
          query: _query,
          manufacturer: _manufacturer,
          collection: _collection,
          category: _category,
          filmFormat: _formatFilter,
          supportsVideo: _videoFilter,
          favouritesOnly: _favouritesOnly,
          favouriteIds: favs,
        );

        return Scaffold(
          backgroundColor: StillColors.matteBlack,
          appBar: AppBar(
            title: Text('Heritage Library (${CameraCatalog.all.length})'),
            actions: [
              IconButton(
                tooltip: 'Favourites',
                icon: Icon(
                  _favouritesOnly ? Icons.star : Icons.star_border,
                  color:
                      _favouritesOnly ? StillColors.amber : StillColors.ivory,
                ),
                onPressed: () => setState(() {
                  _favouritesOnly = !_favouritesOnly;
                  if (_favouritesOnly) {
                    _collection = null;
                    _manufacturer = null;
                  }
                }),
              ),
              if (_manufacturer != null ||
                  _collection != null ||
                  _category != null ||
                  _formatFilter != null ||
                  _videoFilter != null ||
                  _favouritesOnly ||
                  _query.isNotEmpty)
                TextButton(
                  onPressed: _clearAllFilters,
                  child: Text(
                    'ALL',
                    style: StillText.monoSmall.copyWith(
                      color: StillColors.amber,
                    ),
                  ),
                ),
            ],
          ),
          body: Column(
            children: [
              // Search bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() {
                    _query = v;
                    if (v.trim().isNotEmpty) {
                      _collection = null;
                    }
                  }),
                  style: StillText.monoSmall.copyWith(
                    fontSize: 13,
                    color: StillColors.ivory,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search 191 cameras, lenses, formats, years…',
                    hintStyle: StillText.monoSmall.copyWith(
                      color: StillColors.dimSilver,
                    ),
                    prefixIcon: const Icon(
                      Icons.search,
                      size: 18,
                      color: StillColors.mutedSilver,
                    ),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(
                              Icons.close,
                              size: 16,
                              color: StillColors.mutedSilver,
                            ),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: StillColors.graphite,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide:
                          const BorderSide(color: StillColors.graphiteLight),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide:
                          const BorderSide(color: StillColors.graphiteLight),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: StillColors.amber),
                    ),
                  ),
                ),
              ),

              // Curated Heritage Collections strip
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  children: [
                    _FilterPill(
                      label: 'ALL (${CameraCatalog.all.length})',
                      selected: _collection == null &&
                          _manufacturer == null &&
                          !_favouritesOnly &&
                          _category == null &&
                          _formatFilter == null &&
                          _videoFilter == null,
                      onTap: _clearAllFilters,
                    ),
                    for (final col in CameraCatalog.collections)
                      _FilterPill(
                        label: col,
                        selected: _collection == col,
                        onTap: () => setState(() {
                          _favouritesOnly = false;
                          _collection = _collection == col ? null : col;
                        }),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),

              // Scrollable Manufacturer strip (all 16 manufacturers)
              SizedBox(
                height: 30,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  children: [
                    for (final m in CameraManufacturer.values)
                      GestureDetector(
                        onTap: () => setState(() {
                          _favouritesOnly = false;
                          _collection = null;
                          _manufacturer = _manufacturer == m ? null : m;
                        }),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Text(
                            m.upperLabel,
                            style: StillText.dialLabel.copyWith(
                              fontSize: 11,
                              color: _manufacturer == m
                                  ? StillColors.amber
                                  : StillColors.mutedSilver,
                              fontWeight: _manufacturer == m
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Quick format & Film/Digital pills
              SizedBox(
                height: 30,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
                  children: [
                    _MiniChip(
                      label: 'VIDEO',
                      selected: _videoFilter == true,
                      onTap: () => setState(() {
                        _collection = null;
                        _videoFilter = _videoFilter == true ? null : true;
                      }),
                    ),
                    _MiniChip(
                      label: 'STILLS',
                      selected: _videoFilter == false,
                      onTap: () => setState(() {
                        _collection = null;
                        _videoFilter = _videoFilter == false ? null : false;
                      }),
                    ),
                    _MiniChip(
                      label: 'FILM',
                      selected: _category == CameraCategory.analogue,
                      onTap: () => setState(() {
                        _category = _category == CameraCategory.analogue
                            ? null
                            : CameraCategory.analogue;
                      }),
                    ),
                    _MiniChip(
                      label: 'DIGITAL',
                      selected: _category == CameraCategory.digital,
                      onTap: () => setState(() {
                        _category = _category == CameraCategory.digital
                            ? null
                            : CameraCategory.digital;
                      }),
                    ),
                    _MiniChip(
                      label: '35mm',
                      selected: _formatFilter == '135',
                      onTap: () => setState(() {
                        _formatFilter = _formatFilter == '135' ? null : '135';
                      }),
                    ),
                    _MiniChip(
                      label: '120 MF',
                      selected: _formatFilter == '120',
                      onTap: () => setState(() {
                        _formatFilter = _formatFilter == '120' ? null : '120';
                      }),
                    ),
                    _MiniChip(
                      label: '4×5 LF',
                      selected: _formatFilter == 'sheet4x5',
                      onTap: () => setState(() {
                        _formatFilter =
                            _formatFilter == 'sheet4x5' ? null : 'sheet4x5';
                      }),
                    ),
                    _MiniChip(
                      label: 'INSTANT',
                      selected: _formatFilter == 'instant',
                      onTap: () => setState(() {
                        _formatFilter =
                            _formatFilter == 'instant' ? null : 'instant';
                      }),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: StillColors.graphiteLight),

              // Result count header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                child: Row(
                  children: [
                    Text(
                      '${cameras.length} ${cameras.length == 1 ? "CAMERA" : "CAMERAS"}',
                      style: StillText.monoSmall.copyWith(
                        fontSize: 10,
                        letterSpacing: 1.2,
                        color: StillColors.dimSilver,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'TAP ICON FOR PROVENANCE',
                      style: StillText.monoSmall.copyWith(
                        fontSize: 9,
                        letterSpacing: 0.8,
                        color: StillColors.dimSilver,
                      ),
                    ),
                  ],
                ),
              ),

              // Camera cards
              Expanded(
                child: cameras.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _favouritesOnly
                                  ? 'No favourite cameras yet. Tap ★ on any camera.'
                                  : 'No cameras match your current filters.',
                              style: StillText.monoSmall,
                            ),
                            const SizedBox(height: 10),
                            TextButton(
                              onPressed: _clearAllFilters,
                              child: const Text('SHOW ALL CAMERAS'),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                        itemCount: cameras.length + 1,
                        itemBuilder: (ctx, i) {
                          if (i == cameras.length) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(
                                CameraCatalog.disclaimerText,
                                style: StillText.monoSmall.copyWith(
                                  color: StillColors.dimSilver,
                                  fontSize: 10,
                                  height: 1.5,
                                ),
                              ),
                            );
                          }
                          final cam = cameras[i];
                          final selected = cam.id == activeId;
                          final isFav = favs.contains(cam.id);
                          return _CameraCard(
                            camera: cam,
                            selected: selected,
                            isFavorite: isFav,
                            onToggleFavorite: () {
                              HapticFeedback.selectionClick();
                              widget.controller.toggleFavoriteCamera(cam.id);
                            },
                            onSelect: () async {
                              HapticFeedback.mediumImpact();
                              await widget.controller.selectCamera(cam);
                              if (context.mounted) Navigator.of(context).pop();
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: selected ? StillColors.amber : StillColors.graphite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? StillColors.amber : StillColors.graphiteLight,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: StillText.monoSmall.copyWith(
                fontSize: 10,
                color: selected ? StillColors.matteBlack : StillColors.ivory,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      );
}

class _MiniChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _MiniChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: selected
                  ? StillColors.amber.withValues(alpha: 0.18)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: selected ? StillColors.amber : StillColors.graphiteLight,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: StillText.monoSmall.copyWith(
                fontSize: 9,
                letterSpacing: 0.7,
                color: selected ? StillColors.amber : StillColors.mutedSilver,
              ),
            ),
          ),
        ),
      );
}

class _CameraCard extends StatelessWidget {
  final CameraProfile camera;
  final bool selected;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final VoidCallback onSelect;

  const _CameraCard({
    required this.camera,
    required this.selected,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final lensSummary = camera.recommendedLenses.isNotEmpty
        ? camera.recommendedLenses.take(2).join(' · ')
        : camera.mountSystem;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: StillColors.graphite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: selected ? StillColors.amber : StillColors.graphiteLight,
          width: selected ? 1.2 : 0.8,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onSelect,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: photo/silhouette + name + year/format + star
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CameraPhoto(camera: camera, width: 78, height: 64),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          camera.modelName,
                          style: StillText.monoSmall.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: selected
                                ? StillColors.amber
                                : StillColors.ivory,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${camera.introYear} · ${camera.cameraType} · ${camera.recommendedAspect.label}',
                          style: StillText.monoSmall.copyWith(
                            fontSize: 10,
                            color: StillColors.mutedSilver,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${camera.filmFormatLabel} · ${camera.mountSystem}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: StillText.monoSmall.copyWith(
                            fontSize: 9.5,
                            color: StillColors.dimSilver,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    iconSize: 20,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    icon: Icon(
                      isFavorite ? Icons.star : Icons.star_border,
                      color: isFavorite
                          ? StillColors.amber
                          : StillColors.mutedSilver,
                    ),
                    onPressed: onToggleFavorite,
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Same-scene LUT-graded preview + description
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: FilmSampleThumbnail(
                      camera: camera,
                      film: ProfileCatalog.byId(camera.defaultFilmId),
                      width: 104,
                      height: 70,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          camera.description,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: StillColors.ivory,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Best for: ${camera.bestFor}',
                          style: StillText.monoSmall.copyWith(
                            fontSize: 10.5,
                            color: StillColors.mutedSilver,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              if (lensSummary.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'LENSES: $lensSummary',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: StillText.monoSmall.copyWith(
                    fontSize: 9.5,
                    color: StillColors.dimSilver,
                  ),
                ),
              ],

              const SizedBox(height: 10),
              Row(
                children: [
                  if (camera.supportsVideo)
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: StillColors.amber.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Text(
                        'VIDEO',
                        style: StillText.monoSmall.copyWith(
                          fontSize: 9,
                          letterSpacing: 1,
                          color: StillColors.amber,
                        ),
                      ),
                    ),
                  if (camera.monochromeOnly)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: StillColors.graphiteLight),
                      ),
                      child: Text(
                        'MONOCHROME',
                        style: StillText.monoSmall.copyWith(
                          fontSize: 9,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? StillColors.amber : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: selected
                            ? StillColors.amber
                            : StillColors.graphiteLight,
                      ),
                    ),
                    child: Text(
                      selected ? 'SELECTED' : 'USE CAMERA',
                      style: StillText.monoSmall.copyWith(
                        fontSize: 11,
                        letterSpacing: 1.1,
                        color: selected
                            ? StillColors.matteBlack
                            : StillColors.ivory,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
