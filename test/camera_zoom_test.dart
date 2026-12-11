import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:still/core/camera/camera_capabilities.dart';
import 'package:still/core/camera/capture_controller.dart';
import 'package:still/core/camera/native_camera.dart';
import 'package:still/core/color/lut_manager.dart';
import 'package:still/core/storage/film_roll_store.dart';
import 'package:still/core/storage/recipe_store.dart';
import 'package:still/core/storage/settings_store.dart';
import 'package:still/ui/widgets/camera_zoom_controls.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.still/camera');
  late CameraController controller;
  late Directory dir;
  final writes = <double>[];
  Completer<Map<String, dynamic>>? held;

  setUp(() {
    writes.clear();
    held = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'setControls') {
            final z = (call.arguments['zoom'] as num).toDouble();
            writes.add(z);
            if (held != null) return held!.future;
            return {
              'applied': {'zoom': z},
            };
          }
          return null;
        });
    dir = Directory.systemTemp.createTempSync('still-zoom-test');
    controller = CameraController(
      bridge: NativeCameraBridge(),
      lutManager: LutManager(dir),
      recipeStore: RecipeStore(dir),
      filmRollStore: FilmRollStore(dir),
      settingsStore: SettingsStore(dir),
    );
    controller.activeLens = CameraLensInfo.fromMap({
      'id': 'wide',
      'zoomMin': 0.5,
      'zoomMax': 5.0,
    });
    controller.preview = const PreviewSessionInfo(
      textureId: 1,
      width: 640,
      height: 480,
    );
  });

  tearDown(() {
    controller.dispose();
    dir.deleteSync(recursive: true);
  });

  testWidgets('clamps zoom and coalesces rapid updates', (tester) async {
    controller.setZoom(100);
    expect(controller.zoom, 5);
    controller.setZoom(0.1);
    expect(controller.zoom, 0.5);
    controller.setZoom(2.5);
    controller.setZoom(double.nan);
    await tester.pump(const Duration(milliseconds: 40));
    expect(writes, [2.5]);
  });

  testWidgets('serializes changes and retains newest requested zoom', (
    tester,
  ) async {
    held = Completer();
    controller.setZoom(2);
    await tester.pump(const Duration(milliseconds: 40));
    controller.setZoom(4);
    await tester.pump(const Duration(milliseconds: 40));
    expect(writes, [2]);
    final first = held!;
    held = null;
    first.complete({
      'applied': {'zoom': 2.0},
    });
    await tester.pump();
    expect(controller.zoom, 4);
    await tester.pump(const Duration(milliseconds: 40));
    expect(writes, [2, 4]);
  });

  testWidgets(
    'pause cancels queued zoom and unavailable sessions ignore input',
    (tester) async {
      controller.setZoom(3);
      await controller.pauseSession();
      await tester.pump(const Duration(milliseconds: 40));
      expect(writes, isEmpty);
      controller.setZoom(4);
      await tester.pump(const Duration(milliseconds: 40));
      expect(writes, isEmpty);
    },
  );

  testWidgets(
    'zoom controls offer 1x reset, 2x and 3x without overflow on narrow screens',
    (tester) async {
      double? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 280,
              child: CameraZoomControls(
                value: 2.4,
                min: 1,
                max: 5,
                onChanged: (z) => selected = z,
              ),
            ),
          ),
        ),
      );
      // Tapping custom magnification badge resets to 1×
      await tester.tap(find.text('2.4×'));
      expect(selected, 1.0);
      // Tapping 2× and 3× selects those exact presets
      await tester.tap(find.text('2×'));
      expect(selected, 2.0);
      await tester.tap(find.text('3×'));
      expect(selected, 3.0);
      // Tapping 1× resets to 1×
      await tester.tap(find.text('1×'));
      expect(selected, 1.0);
      expect(tester.takeException(), isNull);
    },
  );
}
