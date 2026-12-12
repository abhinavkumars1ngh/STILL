import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/camera/capture_controller.dart';
import '../theme/still_theme.dart';

/// Developer-facing Camera Hardware Diagnostics screen — exposes real
/// Camera2 / AVFoundation discovered devices, logical/physical IDs,
/// active physical sensor ID from CaptureResult, OIS/EIS, high-res sensor
/// streams, and video modes with copy & export support.
class HardwareScreen extends StatelessWidget {
  final CameraController controller;
  const HardwareScreen({super.key, required this.controller});

  Map<String, dynamic> report() {
    final active = controller.activeLens;
    return {
      'schema': 2,
      'capabilities': controller.capabilities?.diagnosticData,
      'activeCamera': {
        'id': active?.id,
        'openId': active?.openId,
        'physicalId': active?.physicalId,
        'activePhysicalIdFromResult': controller.telemetry.activePhysicalId,
        'lensKind': active?.lensKind,
        'zoom': controller.zoom,
        'highResEnabled': controller.settingsStore.settings.highResCapture,
        'maxPhoto': active != null
            ? '${active.maxPhotoWidth}×${active.maxPhotoHeight}'
            : null,
        'ois': active?.oisAvailable,
        'eis': active?.eisAvailable,
      },
      'verification': controller.hardwareChecks,
      'note':
          'No serial numbers, user names, photo paths, GPS or images are exported. Detected does not mean capture verified.',
    };
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final active = controller.activeLens;
          final activePhys =
              controller.telemetry.activePhysicalId ??
              active?.physicalId ??
              active?.openId ??
              active?.id ??
              '—';
          final jsonText = const JsonEncoder.withIndent('  ').convert(report());

          return Scaffold(
            backgroundColor: StillColors.matteBlack,
            appBar: AppBar(
              title: const Text('Camera Hardware'),
              actions: [
                IconButton(
                  icon: const Icon(Icons.copy_outlined, size: 20),
                  tooltip: 'Copy diagnostic report',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: jsonText));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Hardware diagnostic report copied.'),
                      ),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.ios_share, size: 20),
                  tooltip: 'Export diagnostics',
                  onPressed: () => SharePlus.instance.share(
                    ShareParams(
                      text: jsonText,
                      subject: 'STILL camera hardware diagnostics',
                    ),
                  ),
                ),
              ],
            ),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Live Active Sensor Card
                if (active != null)
                  Container(
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: StillColors.graphite,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: StillColors.amber.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ACTIVE CAMERA SOURCE',
                          style: StillText.monoSmall.copyWith(
                            color: StillColors.amber,
                            fontSize: 10,
                            letterSpacing: 1.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          active.label,
                          style: StillText.telemetry.copyWith(fontSize: 15),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'ID: ${active.id} · Active Physical ID: $activePhys\n'
                          'Role: ${active.lensKind} · HW Level: ${active.hardwareLevel}\n'
                          'Zoom: ${controller.zoom.toStringAsFixed(2)}× · '
                          'OIS: ${active.oisAvailable ? "YES" : "NO"} · '
                          'EIS: ${active.eisAvailable ? "YES" : "NO"}\n'
                          'Max Photo: ${active.maxPhotoWidth}×${active.maxPhotoHeight} '
                          '(${active.maxJpegMegapixels.toStringAsFixed(1)}MP)',
                          style: StillText.monoSmall.copyWith(height: 1.45),
                        ),
                      ],
                    ),
                  ),

                Text(
                  'DISCOVERED PHYSICAL & LOGICAL CAMERAS (${controller.capabilities?.cameras.length ?? 0})',
                  style: StillText.monoSmall.copyWith(
                    color: StillColors.mutedSilver,
                    fontSize: 10,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 8),

                for (final camera in controller.capabilities?.cameras ?? [])
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: StillColors.graphite,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: camera.id == active?.id
                            ? StillColors.amber
                            : StillColors.hairline,
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      title: Text(
                        '${camera.label}${camera.isPhysicalSubCamera ? " (Physical)" : (camera.isLogical ? " (Logical)" : "")}',
                        style: StillText.telemetry.copyWith(fontSize: 13),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'ID: ${camera.id} · HW: ${camera.hardwareLevel} · Role: ${camera.lensKind}\n'
                          'Focal: ${camera.focalLengthMm?.toStringAsFixed(2) ?? "?"}mm '
                          '(${camera.focalLength35mm?.toStringAsFixed(1) ?? "?"}mm eq) · '
                          'f/${camera.aperture?.toStringAsFixed(1) ?? "?"}\n'
                          'Pixel Array: ${camera.pixelArrayWidth}×${camera.pixelArrayHeight} · '
                          'Max JPEG: ${camera.maxPhotoWidth}×${camera.maxPhotoHeight}\n'
                          'Hi-Res: ${camera.supportsHighResCapture ? "YES (${camera.highResLabel})" : "NO"} · '
                          'RAW: ${camera.raw ? "YES" : "NO"} · '
                          'OIS: ${camera.oisAvailable ? "YES" : "NO"}\n'
                          'Video: ${camera.videoModes.map((v) => "${v.label}(${v.fps.join("/")})").join(", ")}\n'
                          'Status: ${controller.hardwareChecks[camera.id] ?? "Not yet tested"}',
                          style: StillText.monoSmall.copyWith(
                            fontSize: 10,
                            height: 1.4,
                          ),
                        ),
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
                        child: const Text('TEST'),
                      ),
                    ),
                  ),

                const SizedBox(height: 12),
                ExpansionTile(
                  title: Text(
                    'Raw JSON Diagnostic Report',
                    style: StillText.monoSmall.copyWith(color: StillColors.ivory),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: SelectableText(
                        jsonText,
                        style: StillText.monoSmall.copyWith(fontSize: 10),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
}
