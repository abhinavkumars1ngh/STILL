import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'core/camera/capture_controller.dart';
import 'core/camera/native_camera.dart';
import 'core/color/lut_manager.dart';
import 'core/storage/film_roll_store.dart';
import 'core/storage/recipe_store.dart';
import 'core/storage/settings_store.dart';
import 'ui/screens/camera_screen.dart';
import 'ui/theme/still_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarBrightness: Brightness.dark,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: StillColors.matteBlack,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  final docs = await getApplicationDocumentsDirectory();
  final root = Directory('${docs.path}/still');
  await root.create(recursive: true);

  final settingsStore = SettingsStore(root);
  final recipeStore = RecipeStore(root);
  final filmRollStore = FilmRollStore(root);
  final lutManager = LutManager(root);

  await Future.wait([
    settingsStore.init(),
    recipeStore.init(),
    filmRollStore.init(),
    lutManager.init(),
  ]);

  final controller = CameraController(
    bridge: NativeCameraBridge(),
    lutManager: lutManager,
    recipeStore: recipeStore,
    filmRollStore: filmRollStore,
    settingsStore: settingsStore,
  );

  runApp(StillApp(controller: controller));
}

class StillApp extends StatefulWidget {
  final CameraController controller;
  const StillApp({super.key, required this.controller});

  @override
  State<StillApp> createState() => _StillAppState();
}

class _StillAppState extends State<StillApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.init();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      widget.controller.pauseSession();
    } else if (state == AppLifecycleState.resumed) {
      widget.controller.resumeSession();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'STILL.',
      debugShowCheckedModeBanner: false,
      theme: buildStillTheme(),
      home: CameraScreen(controller: widget.controller),
    );
  }
}
