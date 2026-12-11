import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:still/core/camera_profiles/camera_catalog.dart';
import 'package:still/core/film/profile_catalog.dart';
import 'package:still/core/film/recipe.dart';
import 'package:still/ui/widgets/film_sample_preview.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('bundled photograph renders distinct colour and monochrome recipes', () async {
    final camera = CameraCatalog.all.first;
    final color = ProfileCatalog.byId('an_golden_200');
    final mono = ProfileCatalog.byId('an_mono_400');
    Future<ui.Image> render(FilmRecipe recipe) => FilmSampleCache.getSample(
      camera: camera, film: recipe.profile, recipe: recipe,
    );
    final a = await render(FilmRecipe.fromProfile(color, id: 'a', name: 'a'));
    final b = await render(FilmRecipe.fromProfile(mono, id: 'b', name: 'b').copyWith(grain: 0, halation: 0, bloom: 0));
    expect(a.width, FilmSampleCache.w);
    expect(a.height, FilmSampleCache.h);
    final ca = (await a.toByteData())!.buffer.asUint8List();
    final cb = (await b.toByteData())!.buffer.asUint8List();
    expect(ca, isNot(orderedEquals(cb)));
    var colorful = 0;
    for (var i = 0; i < cb.length; i += 4) {
      expect((cb[i] - cb[i + 1]).abs(), lessThanOrEqualTo(1));
      if ((ca[i] - ca[i + 1]).abs() > 10) colorful++;
    }
    expect(colorful, greaterThan(1000));
    a.dispose(); b.dispose();
  });
}
