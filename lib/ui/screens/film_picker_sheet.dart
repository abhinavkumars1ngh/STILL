import 'package:flutter/material.dart';

import '../../core/camera/capture_controller.dart';
import '../../core/camera_profiles/camera_profile.dart';
import '../theme/still_theme.dart';
import '../widgets/film_sample_preview.dart';

/// Context-aware visual film selector sheet.
/// Shows ONLY the film simulations / colour profiles / film stocks compatible
/// with the active [CameraProfile], each with a live LUT-graded reference-scene
/// thumbnail and plain-English one-line description.
class FilmPickerSheet extends StatelessWidget {
  final CameraController controller;
  const FilmPickerSheet({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final camera = controller.activeCamera;
    final activeFilmId = controller.activeFilm.id;
    final films = camera.compatibleFilms;
    final subtitle = camera.category == CameraCategory.analogue
        ? '${camera.modelName} · ${camera.filmFormatLabel} stocks'
        : '${camera.modelName} · ${camera.monochromeOnly ? 'Monochrome' : 'Colour & Monochrome'} profiles';

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.62,
        minChildSize: 0.42,
        maxChildSize: 0.88,
        builder: (ctx, scrollCtrl) => Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: StillColors.graphiteLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'FILM / COLOUR PROFILE',
                          style: TextStyle(
                            color: StillColors.amber,
                            fontFamily: StillText.mono,
                            fontSize: 11,
                            letterSpacing: 1.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(subtitle, style: StillText.monoSmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: StillColors.graphiteLight),
            Expanded(
              child: ListView.separated(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: films.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final film = films[i];
                  final selected = film.id == activeFilmId;
                  return GestureDetector(
                    onTap: () async {
                      await controller.selectFilm(film);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: StillColors.graphite,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? StillColors.amber
                              : StillColors.graphiteLight,
                          width: selected ? 1.2 : 0.7,
                        ),
                      ),
                      child: Row(
                        children: [
                          FilmSampleThumbnail(
                            camera: camera,
                            film: film,
                            width: 82,
                            height: 56,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      film.name,
                                      style: TextStyle(
                                        color: selected
                                            ? StillColors.amber
                                            : StillColors.ivory,
                                        fontSize: 15,
                                        fontWeight: selected
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                      ),
                                    ),
                                    if (film.mono) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 5, vertical: 1),
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                              color: StillColors.graphiteLight),
                                          borderRadius:
                                              BorderRadius.circular(3),
                                        ),
                                        child: const Text(
                                          'B&W',
                                          style: TextStyle(
                                            color: StillColors.mutedSilver,
                                            fontFamily: StillText.mono,
                                            fontSize: 9,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  film.description,
                                  style: const TextStyle(
                                    color: StillColors.mutedSilver,
                                    fontSize: 12,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (selected)
                            const Padding(
                              padding: EdgeInsets.only(left: 6),
                              child: Icon(Icons.check,
                                  color: StillColors.amber, size: 18),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
