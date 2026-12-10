import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../film/profile_catalog.dart';
import '../film/recipe.dart';

/// Persists custom film recipes and C1–C7 quick-access slots locally.
class RecipeStore extends ChangeNotifier {
  final Directory rootDir;
  final List<FilmRecipe> _customRecipes = [];
  // C1..C7 -> recipeId (can point to a custom recipe or a built-in profile id)
  final Map<String, String> _slots = {};

  static const List<String> slotNames = ['C1', 'C2', 'C3', 'C4', 'C5', 'C6', 'C7'];

  RecipeStore(this.rootDir);

  File get _file => File('${rootDir.path}/recipes.json');

  /// Built-in default recipes (one per catalog profile).
  List<FilmRecipe> get builtInRecipes => ProfileCatalog.all
      .map((p) => FilmRecipe.fromProfile(p, id: 'builtin_${p.id}', name: p.name))
      .toList(growable: false);

  List<FilmRecipe> get customRecipes => List.unmodifiable(_customRecipes);

  List<FilmRecipe> get allRecipes => [..._customRecipes, ...builtInRecipes];

  Map<String, String> get slots => Map.unmodifiable(_slots);

  FilmRecipe? recipeForSlot(String slot) {
    final id = _slots[slot];
    if (id == null) return null;
    return byId(id);
  }

  FilmRecipe? byId(String id) {
    for (final r in _customRecipes) {
      if (r.id == id) return r;
    }
    for (final r in builtInRecipes) {
      if (r.id == id) return r;
    }
    return null;
  }

  Future<void> init() async {
    if (!await rootDir.exists()) {
      await rootDir.create(recursive: true);
    }
    if (await _file.exists()) {
      try {
        final raw = jsonDecode(await _file.readAsString());
        if (raw is Map<String, dynamic>) {
          final list = raw['recipes'];
          if (list is List) {
            _customRecipes
              ..clear()
              ..addAll(list
                  .whereType<Map<String, dynamic>>()
                  .map(FilmRecipe.fromJson));
          }
          final slotMap = raw['slots'];
          if (slotMap is Map) {
            _slots.clear();
            for (final k in slotNames) {
              final v = slotMap[k];
              if (v is String) _slots[k] = v;
            }
          }
        }
      } catch (_) {
        // Corrupted file fallback: keep defaults
      }
    }
    // Seed default C1-C7 assignments if completely empty so slots are useful out of the box
    if (_slots.isEmpty) {
      const defaults = [
        'builtin_jp_documentary_chrome',
        'builtin_jp_nostalgia_negative',
        'builtin_nd_natural',
        'builtin_de_street_depth',
        'builtin_an_portrait_400',
        'builtin_an_tungsten_800',
        'builtin_jp_expressive_mono',
      ];
      for (var i = 0; i < slotNames.length; i++) {
        _slots[slotNames[i]] = defaults[i];
      }
    }
    notifyListeners();
  }

  Future<void> _persist() async {
    final payload = {
      'format': FilmRecipe.fileFormat,
      'schema': FilmRecipe.schemaVersion,
      'recipes': _customRecipes.map((r) => r.toJson()).toList(),
      'slots': _slots,
    };
    await _file.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
  }

  Future<FilmRecipe> saveRecipe(FilmRecipe recipe) async {
    final isBuiltIn = recipe.id.startsWith('builtin_');
    final saved = isBuiltIn
        ? recipe.copyWith(id: 'custom_${DateTime.now().microsecondsSinceEpoch}')
        : recipe;
    final idx = _customRecipes.indexWhere((r) => r.id == saved.id);
    if (idx >= 0) {
      _customRecipes[idx] = saved;
    } else {
      _customRecipes.insert(0, saved);
    }
    await _persist();
    notifyListeners();
    return saved;
  }

  Future<FilmRecipe> renameRecipe(String id, String newName) async {
    final idx = _customRecipes.indexWhere((r) => r.id == id);
    if (idx < 0) throw ArgumentError('Cannot rename built-in or missing recipe');
    final updated = _customRecipes[idx].copyWith(name: newName.trim());
    _customRecipes[idx] = updated;
    await _persist();
    notifyListeners();
    return updated;
  }

  Future<FilmRecipe> duplicateRecipe(FilmRecipe source, {String? name}) async {
    final copy = source.copyWith(
      id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
      name: name ?? '${source.name} Copy',
    );
    _customRecipes.insert(0, copy);
    await _persist();
    notifyListeners();
    return copy;
  }

  Future<void> deleteRecipe(String id) async {
    _customRecipes.removeWhere((r) => r.id == id);
    _slots.removeWhere((_, v) => v == id);
    await _persist();
    notifyListeners();
  }

  Future<void> assignSlot(String slot, String recipeId) async {
    if (!slotNames.contains(slot)) return;
    _slots[slot] = recipeId;
    await _persist();
    notifyListeners();
  }

  String exportRecipes(List<FilmRecipe> recipes) => FilmRecipe.exportJson(recipes);

  Future<List<FilmRecipe>> importRecipes(String jsonText) async {
    final parsed = FilmRecipe.importJson(jsonText);
    final imported = <FilmRecipe>[];
    var seq = 0;
    for (final r in parsed) {
      final unique = r.copyWith(
        id: 'custom_${DateTime.now().microsecondsSinceEpoch}_${seq++}',
      );
      _customRecipes.insert(0, unique);
      imported.add(unique);
    }
    await _persist();
    notifyListeners();
    return imported;
  }
}
