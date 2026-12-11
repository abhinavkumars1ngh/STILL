import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:still/core/camera_profiles/camera_catalog.dart';
import 'package:still/ui/widgets/camera_photo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'every bundled camera photo is decodable and has source credit',
    () async {
      final credits =
          jsonDecode(await rootBundle.loadString('assets/cameras/credits.json'))
              as Map<String, dynamic>;
      expect(credits.keys.toSet(), CameraPhoto.bundledPhotoIds);
      for (final id in CameraPhoto.bundledPhotoIds) {
        final camera = CameraCatalog.byId(id);
        final credit = credits[camera.id] as Map<String, dynamic>;
        expect(credit['asset'], CameraPhoto.assetFor(camera.id));
        expect(credit['author'], isNotEmpty);
        expect(credit['license'], isNotEmpty);
        expect(Uri.parse(credit['source'] as String).scheme, 'https');
        final data = await rootBundle.load(CameraPhoto.assetFor(camera.id));
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final frame = await codec.getNextFrame();
        expect(frame.image.width, greaterThan(100));
        expect(frame.image.height, greaterThan(100));
        frame.image.dispose();
        codec.dispose();
      }
    },
  );

  testWidgets(
    'photo tap opens model photo and attribution without selecting card',
    (tester) async {
      var selected = false;
      final camera = CameraCatalog.all.first;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GestureDetector(
              onTap: () => selected = true,
              child: CameraPhoto(camera: camera),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await tester.tap(find.byType(CameraPhoto));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(camera.modelName), findsOneWidget);
      expect(find.byType(SelectableText), findsOneWidget);
      expect(selected, isFalse);
      await tester.tap(find.text('CLOSE'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
