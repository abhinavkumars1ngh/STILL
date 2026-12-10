import 'package:flutter/material.dart';

import '../../core/camera/capture_controller.dart';
import '../../core/camera_profiles/camera_catalog.dart';
import '../../core/camera_profiles/camera_manufacturer.dart';
import '../../core/camera_profiles/camera_profile.dart';
import '../theme/still_theme.dart';
import '../widgets/camera_silhouette.dart';
import '../widgets/film_sample_preview.dart';

/// Camera Library — lets beginners and enthusiasts browse Fujifilm, Leica and
/// Hasselblad-inspired camera models with silhouettes, LUT-graded sample looks,
/// plain-English descriptions, recommended scenarios, and favourites.
class CameraLibraryScreen extends StatefulWidget {
  final CameraController controller;
  const CameraLibraryScreen({super.key, required this.controller});

  @override
  State<CameraLibraryScreen> createState() => _CameraLibraryScreenState();
}

class _CameraLibraryScreenState extends State<CameraLibraryScreen> {
  CameraManufacturer? _filter; // null = active manufacturer or favourites
  bool _favouritesOnly = false;

  @override
  void initState() {
    super.initState();
    _filter = widget.controller.activeCamera.manufacturer;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([widget.controller, widget.controller.settingsStore]),
      builder: (context, _) {
        final favs = widget.controller.settingsStore.settings.favoriteCameraIds;
        final activeId = widget.controller.activeCamera.id;
        final cameras = _favouritesOnly
            ? CameraCatalog.all.where((c) => favs.contains(c.id)).toList()
            : (_filter == null
                ? CameraCatalog.all
                : CameraCatalog.forManufacturer(_filter!));

        return Scaffold(
          backgroundColor: StillColors.matteBlack,
          appBar: AppBar(
            title: const Text('Camera Library'),
            actions: [
              IconButton(
                tooltip: 'Favourites',
                icon: Icon(
                  _favouritesOnly ? Icons.star : Icons.star_border,
                  color: _favouritesOnly ? StillColors.amber : StillColors.ivory,
                ),
                onPressed: () =>
                    setState(() => _favouritesOnly = !_favouritesOnly),
              ),
            ],
          ),
          body: Column(
            children: [
              // Manufacturer filter bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final m in CameraManufacturer.values)
                      GestureDetector(
                        onTap: () => setState(() {
                          _favouritesOnly = false;
                          _filter = m;
                        }),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 6),
                          child: Text(
                            m.upperLabel,
                            style: StillText.dialLabel.copyWith(
                              color: (!_favouritesOnly && _filter == m)
                                  ? StillColors.amber
                                  : StillColors.mutedSilver,
                              fontWeight: (!_favouritesOnly && _filter == m)
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1, color: StillColors.graphiteLight),

              // Camera cards
              Expanded(
                child: cameras.isEmpty
                    ? const Center(
                        child: Text(
                          'No favourite cameras yet. Tap ★ on any camera.',
                          style: StillText.monoSmall,
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                        itemCount: cameras.length + 1,
                        itemBuilder: (ctx, i) {
                          if (i == cameras.length) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(
                                'All camera profiles are original STILL. software '
                                'interpretations inspired by the referenced cameras’ '
                                'photographic aesthetics — not official manufacturer '
                                'colour science. EXIF metadata always retains your '
                                'actual smartphone hardware.',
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
                            onToggleFavorite: () =>
                                widget.controller.toggleFavoriteCamera(cam.id),
                            onSelect: () async {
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
    return GestureDetector(
      onTap: onSelect,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: StillColors.graphite,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? StillColors.amber : StillColors.graphiteLight,
            width: selected ? 1.2 : 0.7,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Original silhouette + LUT-graded sample look
                Column(
                  children: [
                    CameraSilhouette(
                      kind: camera.silhouette,
                      width: 82,
                      height: 46,
                      color: selected ? StillColors.amber : StillColors.ivory,
                    ),
                    const SizedBox(height: 8),
                    FilmSampleThumbnail(
                      camera: camera,
                      film: camera.defaultFilm,
                      width: 82,
                      height: 54,
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              camera.modelName,
                              style: TextStyle(
                                color: selected
                                    ? StillColors.amber
                                    : StillColors.ivory,
                                fontFamily: StillText.serif,
                                fontSize: 17,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: onToggleFavorite,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                isFavorite ? Icons.star : Icons.star_border,
                                size: 18,
                                color: isFavorite
                                    ? StillColors.amber
                                    : StillColors.mutedSilver,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${camera.filmFormatLabel} · ${camera.compatibleFilms.length} looks · ${camera.recommendedAspect.label}',
                        style: StillText.monoSmall
                            .copyWith(color: StillColors.dimSilver, fontSize: 10),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        camera.description,
                        style: const TextStyle(
                          color: StillColors.ivory,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Best for ${camera.bestFor}',
                        style: const TextStyle(
                          color: StillColors.mutedSilver,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  'Default: ${camera.defaultFilm.name}',
                  style: StillText.monoSmall.copyWith(fontSize: 10.5),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: selected ? StillColors.amber : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected
                          ? StillColors.amber
                          : StillColors.graphiteLight,
                    ),
                  ),
                  child: Text(
                    selected ? 'ACTIVE' : 'SELECT',
                    style: StillText.monoSmall.copyWith(
                      color:
                          selected ? StillColors.matteBlack : StillColors.ivory,
                      fontWeight: FontWeight.w600,
                      fontSize: 10.5,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
