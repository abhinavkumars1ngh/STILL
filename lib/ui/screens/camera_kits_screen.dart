import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/camera/capture_controller.dart';
import '../../core/camera_profiles/camera_catalog.dart';
import '../../core/camera_profiles/iconic_kits.dart';
import '../../core/film/profile_catalog.dart';
import '../theme/still_theme.dart';
import '../widgets/film_sample_preview.dart';

/// Camera Kits screen — showcases STILL.'s curated Iconic Kits (one-tap
/// historically grounded camera + reference lens + film + format + frame
/// combinations) alongside the user's own saved custom kits.
class CameraKitsScreen extends StatelessWidget {
  final CameraController controller;
  const CameraKitsScreen({super.key, required this.controller});

  Future<void> _saveCurrentKit(BuildContext context) async {
    final text = TextEditingController(
      text:
          '${controller.activeCamera.shortModelName} · ${controller.activeFilm.shortName}',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: StillColors.graphite,
        title: const Text('Save current kit', style: StillText.monoSmall),
        content: TextField(
          controller: text,
          autofocus: true,
          style: StillText.monoSmall.copyWith(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, text.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await controller.saveKit(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: StillColors.matteBlack,
      appBar: AppBar(
        title: const Text('Iconic Kits'),
        actions: [
          TextButton.icon(
            onPressed: () => _saveCurrentKit(context),
            icon: const Icon(Icons.add, size: 16, color: StillColors.amber),
            label: Text(
              'SAVE CURRENT',
              style: StillText.monoSmall.copyWith(color: StillColors.amber),
            ),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final saved = controller.savedKits;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              // Section: Curated Iconic Kits
              Text(
                'ICONIC PHOTOGRAPHIC KITS (${IconicKitCatalog.all.length})',
                style: StillText.monoSmall.copyWith(
                  fontSize: 10,
                  letterSpacing: 1.4,
                  color: StillColors.amber,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'One-tap camera, film, format and border pairings inspired by photographic heritage.',
                style: StillText.monoSmall.copyWith(
                  fontSize: 11,
                  color: StillColors.mutedSilver,
                ),
              ),
              const SizedBox(height: 12),

              for (final kit in IconicKitCatalog.all)
                _IconicKitCard(
                  kit: kit,
                  active: controller.activeCamera.id == kit.cameraId &&
                      controller.activeFilm.id == kit.filmId,
                  onApply: () async {
                    HapticFeedback.mediumImpact();
                    await controller.applyIconicKit(kit);
                    if (context.mounted) Navigator.pop(context);
                  },
                ),

              const SizedBox(height: 18),
              const Divider(color: StillColors.graphiteLight),
              const SizedBox(height: 12),

              // Section: User's Saved Kits
              Row(
                children: [
                  Text(
                    'MY SAVED KITS (${saved.length})',
                    style: StillText.monoSmall.copyWith(
                      fontSize: 10,
                      letterSpacing: 1.4,
                      color: StillColors.mutedSilver,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => _saveCurrentKit(context),
                    child: const Text('+ SAVE CURRENT'),
                  ),
                ],
              ),
              if (saved.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'No custom kits saved yet. Dial in any camera, film, aspect and frame, then tap Save Current.',
                    style: StillText.monoSmall.copyWith(
                      color: StillColors.dimSilver,
                      fontSize: 11,
                    ),
                  ),
                )
              else
                ...saved.asMap().entries.map((e) {
                  final camId = e.value['camera'] as String? ?? '';
                  final cam = CameraCatalog.byId(camId);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: StillColors.graphite,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: StillColors.graphiteLight),
                    ),
                    child: ListTile(
                      title: Text(
                        e.value['name'] as String,
                        style: StillText.monoSmall.copyWith(
                          fontSize: 13,
                          color: StillColors.ivory,
                        ),
                      ),
                      subtitle: Text(
                        cam.modelName,
                        style: StillText.monoSmall.copyWith(
                          color: StillColors.mutedSilver,
                        ),
                      ),
                      onTap: () async {
                        await controller.applyKit(e.value);
                        if (context.mounted) Navigator.pop(context);
                      },
                      trailing: IconButton(
                        tooltip: 'Delete kit',
                        icon: const Icon(
                          Icons.delete_outline,
                          color: StillColors.mutedSilver,
                        ),
                        onPressed: () => controller.deleteKit(e.key),
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}

class _IconicKitCard extends StatelessWidget {
  final IconicKit kit;
  final bool active;
  final VoidCallback onApply;

  const _IconicKitCard({
    required this.kit,
    required this.active,
    required this.onApply,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: StillColors.graphite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: active ? StillColors.amber : StillColors.graphiteLight,
          width: active ? 1.2 : 0.8,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onApply,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: FilmSampleThumbnail(
                  camera: kit.camera,
                  film: ProfileCatalog.byId(kit.filmId),
                  width: 78,
                  height: 78,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            kit.title,
                            style: StillText.monoSmall.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: active
                                  ? StillColors.amber
                                  : StillColors.ivory,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: StillColors.graphiteLight,
                            ),
                          ),
                          child: Text(
                            kit.aspect.label,
                            style: StillText.monoSmall.copyWith(
                              fontSize: 9,
                              color: StillColors.mutedSilver,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      kit.comboLine,
                      style: StillText.monoSmall.copyWith(
                        fontSize: 10.5,
                        color: StillColors.amber,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      kit.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: StillColors.mutedSilver,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
