import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/camera/capture_controller.dart';

class HardwareScreen extends StatelessWidget {
  final CameraController controller;
  const HardwareScreen({super.key, required this.controller});

  Map<String, dynamic> report() => {
    'schema': 1,
    'capabilities': controller.capabilities?.diagnosticData,
    'activeCamera': controller.activeLens?.id,
    'zoom': controller.zoom,
    'verification': controller.hardwareChecks,
    'note':
        'No serial numbers, user names, photo paths, GPS or images are exported. Detected does not mean capture verified.',
  };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Camera Hardware'),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share),
            tooltip: 'Export diagnostics',
            onPressed: () => SharePlus.instance.share(
              ShareParams(
                text: const JsonEncoder.withIndent('  ').convert(report()),
                subject: 'STILL camera hardware diagnostics',
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Physical phone cameras', style: TextStyle(fontSize: 22)),
          const Text(
            'Camera bodies and lenses in the creative libraries are simulations. The devices below are reported by your operating system. Tap Test preview to check access, then use the shutter to verify a real still capture.',
          ),
          for (final camera in controller.capabilities?.cameras ?? [])
            Card(
              child: ListTile(
                title: Text(camera.label),
                subtitle: Text(
                  '${camera.id}\n${camera.focalLengthMm?.toStringAsFixed(2) ?? "Unknown"} mm physical · ${camera.focalLength35mm?.toStringAsFixed(1) ?? "Unknown"} mm equivalent\n'
                  '${camera.maxPhotoWidth}×${camera.maxPhotoHeight} · RAW ${camera.raw ? "available" : "unavailable"}\n'
                  'Zoom ${camera.zoomMin}–${camera.zoomMax}× · Closest focus ${camera.minFocusDistanceM?.toStringAsFixed(2) ?? "unknown"} m\n'
                  '${controller.hardwareChecks[camera.id] ?? "Not yet tested"}',
                ),
                trailing: TextButton(
                  onPressed: controller.starting
                      ? null
                      : () async {
                          await controller.selectLens(camera);
                          if (context.mounted &&
                              controller.errorMessage == null) {
                            Navigator.pop(context);
                          }
                        },
                  child: const Text('Test preview'),
                ),
              ),
            ),
          const SizedBox(height: 16),
          ExpansionTile(
            title: const Text('Full diagnostic report'),
            children: [
              SelectableText(
                const JsonEncoder.withIndent('  ').convert(report()),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
