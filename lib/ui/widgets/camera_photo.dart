import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/camera_profiles/camera_profile.dart';
import '../theme/still_theme.dart';

/// Bundled model-specific photographs, available without a network connection.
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

  Future<void> _showPhoto(BuildContext context) async {
    final json = await rootBundle.loadString('assets/cameras/credits.json');
    final credit =
        (jsonDecode(json) as Map<String, dynamic>)[camera.id]
            as Map<String, dynamic>;
    if (!context.mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(camera.modelName),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Image.asset(assetFor(camera.id), fit: BoxFit.contain),
              const SizedBox(height: 12),
              SelectableText(
                '${credit['author']}\n${credit['license']}\n'
                '${credit['source']}\n${credit['licenseUrl']}',
                style: const TextStyle(fontSize: 12),
              ),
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
    label: 'View ${camera.modelName} photograph and credit',
    child: GestureDetector(
      onTap: () => _showPhoto(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: width,
          height: height,
          color: StillColors.matteBlack,
          child: Image.asset(
            assetFor(camera.id),
            fit: BoxFit.contain,
            cacheWidth: 400,
            excludeFromSemantics: true,
          ),
        ),
      ),
    ),
  );
}
