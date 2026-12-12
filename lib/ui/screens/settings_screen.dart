import 'package:flutter/material.dart';

import '../../core/camera/capture_controller.dart';
import '../../core/storage/settings_store.dart';
import '../theme/still_theme.dart';
import 'hardware_screen.dart';
import 'camera_kits_screen.dart';

/// STILL. Camera & Application Settings, plus live hardware capability readout.
class SettingsScreen extends StatefulWidget {
  final CameraController controller;
  const SettingsScreen({super.key, required this.controller});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _sigCtrl;

  @override
  void initState() {
    super.initState();
    _sigCtrl = TextEditingController(
      text: widget.controller.settingsStore.settings.defaultSignature,
    );
  }

  @override
  void dispose() {
    _sigCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.controller.settingsStore;
    final lens = widget.controller.activeLens;
    final caps = widget.controller.capabilities;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final s = store.settings;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
            children: [
              ListTile(
                title: const Text('Camera Hardware'),
                subtitle: const Text(
                  'Physical cameras, access tests & diagnostics',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        HardwareScreen(controller: widget.controller),
                  ),
                ),
              ),
              ListTile(
                title: const Text('Iconic Kits & Saved Setups'),
                subtitle: const Text(
                  'Curated heritage kits plus your own saved camera setups',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        CameraKitsScreen(controller: widget.controller),
                  ),
                ),
              ),
              _section('IMAGE CAPTURE'),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Output Format'),
                subtitle: Text(
                  lens?.heif == true
                      ? 'JPEG (universal) or HEIF (high efficiency)'
                      : 'HEIF not supported on this lens — using JPEG',
                  style: StillText.monoSmall,
                ),
                trailing: SegmentedButton<String>(
                  segments: [
                    const ButtonSegment(value: 'jpeg', label: Text('JPEG')),
                    ButtonSegment(
                      value: 'heif',
                      label: const Text('HEIF'),
                      enabled: lens?.heif == true,
                    ),
                  ],
                  selected: {lens?.heif == true ? s.captureFormat : 'jpeg'},
                  onSelectionChanged: (v) =>
                      store.update((c) => c.copyWith(captureFormat: v.first)),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('RAW + Processed Capture (DNG)'),
                subtitle: Text(
                  lens?.raw == true
                      ? 'Saves genuine Bayer DNG alongside processed image'
                      : 'Active lens does not support Bayer RAW — honest fallback to highest-quality processed capture',
                  style: StillText.monoSmall,
                ),
                value: s.captureRaw,
                onChanged: (v) =>
                    store.update((c) => c.copyWith(captureRaw: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Retain Uncropped Original'),
                subtitle: const Text(
                  'Enables before/after comparison & non-destructive reprocessing',
                  style: StillText.monoSmall,
                ),
                value: s.retainOriginal,
                onChanged: (v) =>
                    store.update((c) => c.copyWith(retainOriginal: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Save Both Framed & Unframed'),
                subtitle: const Text(
                  'When a border is active, also keep a clean processed copy',
                  style: StillText.monoSmall,
                ),
                value: s.saveBothFramedAndUnframed,
                onChanged: (v) => store.update(
                  (c) => c.copyWith(saveBothFramedAndUnframed: v),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Automatic Camera Frame'),
                subtitle: const Text(
                  'Apply each camera’s recommended frame when switching cameras',
                  style: StillText.monoSmall,
                ),
                value: s.autoRecommendedFrame,
                onChanged: (v) =>
                    store.update((c) => c.copyWith(autoRecommendedFrame: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Camera-Specific Viewfinder Guides'),
                subtitle: const Text(
                  'Subtle rangefinder framelines, medium-format matte screen & large-format guides',
                  style: StillText.monoSmall,
                ),
                value: s.cameraExperiences,
                onChanged: (v) =>
                    store.update((c) => c.copyWith(cameraExperiences: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Creative Video Simulation'),
                subtitle: const Text(
                  'Allow video recording on stills-only & analogue cameras (off = authentic stills-only)',
                  style: StillText.monoSmall,
                ),
                value: s.creativeVideoOverride,
                onChanged: (v) =>
                    widget.controller.setCreativeVideoOverride(v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-Save to Photo Library'),
                subtitle: const Text(
                  'Uses write-only photo library permission (no full library read)',
                  style: StillText.monoSmall,
                ),
                value: s.autoSaveToLibrary,
                onChanged: (v) =>
                    store.update((c) => c.copyWith(autoSaveToLibrary: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Mirror Front Camera'),
                value: s.mirrorFront,
                onChanged: (v) =>
                    store.update((c) => c.copyWith(mirrorFront: v)),
              ),

              const Divider(height: 24),
              _section('ANALOGUE EXPERIENCE'),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Virtual Film Roll Mode'),
                subtitle: Text(s.virtualRoll.label, style: StillText.monoSmall),
                trailing: DropdownButton<VirtualRollMode>(
                  dropdownColor: StillColors.graphite,
                  value: s.virtualRoll,
                  items: VirtualRollMode.values
                      .map(
                        (m) => DropdownMenuItem(value: m, child: Text(m.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      store.update((c) => c.copyWith(virtualRoll: v));
                    }
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: TextField(
                  controller: _sigCtrl,
                  onChanged: (v) =>
                      store.update((c) => c.copyWith(defaultSignature: v)),
                  style: const TextStyle(color: StillColors.ivory),
                  decoration: const InputDecoration(
                    labelText: 'Default Photographer Signature',
                    labelStyle: StillText.monoSmall,
                    filled: true,
                    fillColor: StillColors.graphite,
                  ),
                ),
              ),

              const Divider(height: 24),
              _section('TACTILE & PERFORMANCE'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Haptic Feedback'),
                value: s.haptics,
                onChanged: (v) => store.update((c) => c.copyWith(haptics: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Shutter Sound'),
                subtitle: const Text(
                  'Subject to device silent switch & regional regulations',
                  style: StillText.monoSmall,
                ),
                value: s.shutterSound,
                onChanged: (v) =>
                    store.update((c) => c.copyWith(shutterSound: v)),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Live Preview Quality'),
                subtitle: Text(
                  'Thermal state: ${widget.controller.thermalState.toUpperCase()}',
                  style: StillText.monoSmall,
                ),
                trailing: DropdownButton<String>(
                  dropdownColor: StillColors.graphite,
                  value: s.previewQuality,
                  items: const [
                    DropdownMenuItem(value: 'auto', child: Text('Adaptive')),
                    DropdownMenuItem(value: 'high', child: Text('High')),
                    DropdownMenuItem(
                      value: 'balanced',
                      child: Text('Balanced'),
                    ),
                    DropdownMenuItem(
                      value: 'low',
                      child: Text('Battery Saver'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      store.update((c) => c.copyWith(previewQuality: v));
                    }
                  },
                ),
              ),

              const Divider(height: 24),
              _section('DETECTED HARDWARE CAPABILITIES'),
              if (caps == null || caps.cameras.isEmpty)
                const Text(
                  'No camera capabilities reported yet.',
                  style: StillText.monoSmall,
                )
              else
                ...caps.cameras.map(
                  (cam) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: StillColors.graphite,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${cam.label} (${cam.position.toUpperCase()} · ${cam.shortFocalLabel})',
                          style: StillText.telemetry.copyWith(
                            color: StillColors.amber,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Max: ${cam.maxPhotoWidth}×${cam.maxPhotoHeight}  '
                          '${cam.aperture != null ? 'f/${cam.aperture!.toStringAsFixed(1)} fixed' : ''}\n'
                          'ISO ${cam.minIso.round()}–${cam.maxIso.round()}  ·  '
                          'RAW: ${cam.raw ? 'YES' : 'NO'}  ·  HEIF: ${cam.heif ? 'YES' : 'NO'}\n'
                          'Manual Exp: ${cam.manualExposure ? 'YES' : 'NO'}  ·  '
                          'MF: ${cam.manualFocus ? 'YES' : 'NO'}  ·  '
                          'Manual WB: ${cam.manualWhiteBalance ? 'YES' : 'NO'}',
                          style: StillText.monoSmall,
                        ),
                      ],
                    ),
                  ),
                ),

              const Divider(height: 24),
              _section('PRIVACY & OFFLINE'),
              const Text(
                'STILL. processes every photograph locally on your device. '
                'No cloud uploads, no accounts, no analytics, no ads, and no GPS location '
                'permissions are requested.',
                style: StillText.monoSmall,
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: 'STILL.',
                  applicationVersion: '1.0.0',
                  applicationLegalese: 'A moment, as you remember it.',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: StillColors.ivory,
                  side: const BorderSide(color: StillColors.graphiteLight),
                ),
                child: const Text(
                  'OPEN SOURCE LICENCES',
                  style: StillText.monoSmall,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 6),
    child: Text(
      title,
      style: StillText.monoSmall.copyWith(
        color: StillColors.amber,
        letterSpacing: 1.5,
      ),
    ),
  );
}
