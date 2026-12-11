import 'package:flutter/material.dart';
import '../../core/camera/capture_controller.dart';

class CameraKitsScreen extends StatelessWidget {
  final CameraController controller;
  const CameraKitsScreen({super.key, required this.controller});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Camera Kits')),
    body: AnimatedBuilder(
      animation: controller,
      builder: (context, _) => ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Save current camera kit'),
            subtitle: const Text(
              'Body, lens, film, development, aspect and frame',
            ),
            onTap: () async {
              final text = TextEditingController(
                text:
                    '${controller.activeCamera.shortModelName} · ${controller.activeFilm.shortName}',
              );
              final name = await showDialog<String>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Name this kit'),
                  content: TextField(controller: text, autofocus: true),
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
            },
          ),
          ...controller.savedKits.asMap().entries.map(
            (e) => ListTile(
              title: Text(e.value['name'] as String),
              subtitle: Text(e.value['camera'] as String),
              onTap: () async {
                await controller.applyKit(e.value);
                if (context.mounted) Navigator.pop(context);
              },
              trailing: IconButton(
                tooltip: 'Delete kit',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => controller.deleteKit(e.key),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
