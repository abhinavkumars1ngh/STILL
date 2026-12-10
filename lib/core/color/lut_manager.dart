import 'dart:convert';
import 'dart:io';

import '../film/color_pipeline.dart';
import '../film/recipe.dart';
import 'cube_parser.dart';
import 'lut3d.dart';

class ImportedLutInfo {
  final String id;
  final String name;
  final String filePath;
  final int originalSize;

  const ImportedLutInfo({
    required this.id,
    required this.name,
    required this.filePath,
    required this.originalSize,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'filePath': filePath,
        'originalSize': originalSize,
      };

  factory ImportedLutInfo.fromJson(Map<String, dynamic> j) => ImportedLutInfo(
        id: j['id'] as String,
        name: j['name'] as String,
        filePath: j['filePath'] as String,
        originalSize: (j['originalSize'] as num?)?.toInt() ?? 33,
      );
}

/// Manages baked recipe LUTs and user-imported `.cube` LUT files stored locally.
class LutManager {
  final Directory rootDir;
  final LutBaker _baker = LutBaker();
  final Map<String, Lut3D> _importedCache = {};
  List<ImportedLutInfo> _imported = [];

  LutManager(this.rootDir);

  List<ImportedLutInfo> get importedLuts => List.unmodifiable(_imported);

  Directory get _lutsDir => Directory('${rootDir.path}/luts');
  File get _indexFile => File('${_lutsDir.path}/index.json');

  Future<void> init() async {
    if (!await _lutsDir.exists()) {
      await _lutsDir.create(recursive: true);
    }
    if (await _indexFile.exists()) {
      try {
        final raw = jsonDecode(await _indexFile.readAsString());
        if (raw is List) {
          _imported = raw
              .whereType<Map<String, dynamic>>()
              .map(ImportedLutInfo.fromJson)
              .where((e) => File(e.filePath).existsSync())
              .toList();
        }
      } catch (_) {
        _imported = [];
      }
    }
  }

  Future<void> _saveIndex() async {
    await _indexFile.writeAsString(
      const JsonEncoder.withIndent('  ')
          .convert(_imported.map((e) => e.toJson()).toList()),
    );
  }

  /// Imports a `.cube` file from [sourcePath], validates and normalises it
  /// (testing parse immediately), and copies it into local app storage.
  Future<ImportedLutInfo> importCubeFile(String sourcePath, {String? customName}) async {
    final text = await File(sourcePath).readAsString();
    final parsed = CubeParser.parse(
      text,
      fallbackTitle: customName ?? sourcePath.split('/').last.replaceAll('.cube', ''),
    );
    final normalised = parsed.size == 33 ? parsed : parsed.resample(33);
    final id = 'lut_${DateTime.now().microsecondsSinceEpoch}';
    final outPath = '${_lutsDir.path}/$id.cube';
    await File(outPath).writeAsString(CubeParser.serialise(normalised));
    final info = ImportedLutInfo(
      id: id,
      name: customName ?? parsed.title,
      filePath: outPath,
      originalSize: parsed.size,
    );
    _imported.add(info);
    _importedCache[id] = normalised;
    await _saveIndex();
    return info;
  }

  Future<void> deleteImportedLut(String id) async {
    final idx = _imported.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    final info = _imported.removeAt(idx);
    _importedCache.remove(id);
    final f = File(info.filePath);
    if (await f.exists()) await f.delete();
    await _saveIndex();
  }

  Future<Lut3D?> loadImportedLut(String id) async {
    if (_importedCache.containsKey(id)) return _importedCache[id];
    final info = _imported.where((e) => e.id == id).firstOrNull;
    if (info == null) return null;
    final f = File(info.filePath);
    if (!await f.exists()) return null;
    final lut = CubeParser.parse(await f.readAsString(), fallbackTitle: info.name);
    final norm = lut.size == 33 ? lut : lut.resample(33);
    _importedCache[id] = norm;
    return norm;
  }

  /// Resolves the 33³ LUT for [recipe], optionally composing an imported `.cube`
  /// LUT on top (blended by [recipe.intensity]).
  Future<Lut3D> resolveLut(FilmRecipe recipe, {String? importedLutId}) async {
    final base = _baker.bake(recipe, size: 33);
    if (importedLutId == null) return base;
    final ext = await loadImportedLut(importedLutId);
    if (ext == null) return base;
    final composed = base.then(ext, outSize: 33);
    return recipe.intensity >= 0.999 ? composed : base.mix(composed, recipe.intensity);
  }

  /// Synchronous recipe LUT baking (for built-in recipes).
  Lut3D bakeSync(FilmRecipe recipe) => _baker.bake(recipe, size: 33);
}
