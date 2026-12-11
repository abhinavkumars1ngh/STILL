import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:still/core/storage/settings_store.dart';
import 'package:still/core/film/recipe.dart';
import 'package:still/core/film/film_stock.dart';
import 'package:still/core/lenses/optical_settings.dart';

void main(){
  test('rapid recipe saves remain atomic and preserve kits, favourites and legacy settings',()async{
    final root=await Directory.systemTemp.createTemp('still-library');
    try{
      final store=SettingsStore(root);await store.init();
      final recipe=FilmRecipe.fromProfile(FilmStockCatalog.profiles.first,id:'kit').copyWith(optics:const OpticalSettings(lensId:'reference',family:'tiltShift',strength:.7,focusY:.3),development:'push1');
      await store.update((s)=>s.copyWith(defaultSignature:'Test photographer',library:{'favorites':[recipe.baseProfileId],'kits':[{'name':'Street','camera':'leica_m6','recipe':recipe.toJson()}]}));
      await Future.wait(List.generate(15,(i)=>store.update((s)=>s.copyWith(library:{...s.library,'last_leica_m6':recipe.copyWith(exposure:i/10).toJson()}))));
      final restored=SettingsStore(root);await restored.init();
      expect(restored.settings.defaultSignature,'Test photographer');
      expect(restored.settings.library['favorites'],[recipe.baseProfileId]);
      final last=FilmRecipe.fromJson(Map<String,dynamic>.from(restored.settings.library['last_leica_m6']));
      expect(last.exposure,1.4);expect(last.optics.family,'tiltShift');expect(last.development,'push1');
      expect((restored.settings.library['kits'] as List).single['name'],'Street');
      expect(AppSettings.fromJson({'defaultSignature':'Legacy'}).library,isEmpty);
    }finally{await root.delete(recursive:true);}
  });
}
