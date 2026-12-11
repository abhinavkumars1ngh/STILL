import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/camera_profiles/camera_profile.dart';
import '../theme/still_theme.dart';
import 'camera_silhouette.dart';

/// Renders a bundled licensed photograph when available for a camera model,
/// falling back cleanly to the camera's original vector silhouette.
class CameraPhoto extends StatelessWidget {
  final CameraProfile camera;
  final double width;
  final double height;

  const CameraPhoto({
    super.key,
    required this.camera,
    this.width = 82,
    this.height = 68,
  });

  static String assetFor(String cameraId) => 'assets/cameras/$cameraId.jpg';

  /// The 21 cameras that include bundled CC-licensed reference photographs.
  static const Set<String> bundledPhotoIds = {
    'fuji_x100vi',
    'fuji_x100v',
    'fuji_xt5',
    'fuji_xpro3',
    'fuji_xs20',
    'fuji_gfx100ii',
    'fuji_gfx100sii',
    'leica_m11',
    'leica_m10',
    'leica_m11_mono',
    'leica_q3',
    'leica_q2',
    'leica_sl3',
    'leica_m6',
    'leica_m3',
    'hassy_x2d100c',
    'hassy_x1dii50c',
    'hassy_907x',
    'hassy_500cm',
    'hassy_503cw',
    'hassy_xpan',
  };

  static bool hasBundledPhoto(String cameraId) =>
      bundledPhotoIds.contains(cameraId);

  Future<void> _showInfo(BuildContext context) async {
    Map<String, dynamic>? credit;
    if (hasBundledPhoto(camera.id)) {
      try {
        final json = await rootBundle.loadString('assets/cameras/credits.json');
        credit =
            (jsonDecode(json) as Map<String, dynamic>)[camera.id]
                as Map<String, dynamic>?;
      } catch (_) {}
    }
    if (!context.mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: StillColors.graphite,
        title: Text(
          camera.modelName,
          style: StillText.monoSmall.copyWith(
            fontSize: 15,
            color: StillColors.ivory,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (credit != null) ...[
                Image.asset(assetFor(camera.id), fit: BoxFit.contain),
                const SizedBox(height: 12),
                SelectableText(
                  '${credit['author']}\n${credit['license']}\n'
                  '${credit['source']}\n${credit['licenseUrl']}',
                  style: const TextStyle(fontSize: 12),
                ),
              ] else ...[
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: CameraSilhouette(
                      kind: camera.silhouette,
                      width: 112,
                      height: 74,
                      color: StillColors.amber,
                    ),
                  ),
                ),
                SelectableText(
                  '${camera.cameraType} · ${camera.introYear}\n'
                  'Format: ${camera.filmFormatLabel}\n'
                  'Mount: ${camera.mountSystem}\n'
                  '${camera.historicalNotes.isNotEmpty ? "\n${camera.historicalNotes}\n" : ""}'
                  '${camera.sourceReference.isNotEmpty ? "\nReference: ${camera.sourceReference}\n" : ""}'
                  '\n${camera.disclaimerNote}',
                  style: const TextStyle(fontSize: 12, height: 1.45),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('CLOSE'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'View ${camera.modelName} details and credit',
        child: GestureDetector(
          onTap: () => _showInfo(context),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: width,
              height: height,
              color: StillColors.matteBlack,
              alignment: Alignment.center,
              child: hasBundledPhoto(camera.id)
                  ? Image.asset(
                      assetFor(camera.id),
                      fit: BoxFit.contain,
                      cacheWidth: 400,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => CameraSilhouette(
                        kind: camera.silhouette,
                        width: width * 0.85,
                        height: height * 0.72,
                        color: StillColors.ivory,
                      ),
                    )
                  : CameraSilhouette(
                      kind: camera.silhouette,
                      width: width * 0.85,
                      height: height * 0.72,
                      color: StillColors.ivory,
                    ),
            ),
          ),
        ),
      );
}
