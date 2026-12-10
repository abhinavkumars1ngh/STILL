import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../film/recipe.dart';
import '../frame/frame_settings.dart';
import '../metadata/capture_metadata.dart';

class FilmPhotoEntry {
  final String id;
  final DateTime capturedAt;
  final CaptureMetadata metadata;
  final FilmRecipe recipe;
  final FrameSettings frameSettings;
  final String originalPath; // full-res unprocessed camera output
  final String processedPath; // full-res processed (unframed or framed depending on settings)
  final String? framedPath; // optional separate framed copy when saving both
  final String? rawPath; // genuine Bayer RAW DNG if captured
  final String? thumbnailPath;
  final String? rawFallbackReason;
  final int width;
  final int height;
  final bool favourite;
  final int frameNumber; // 1..36 in film roll mode or sequential counter
  final int rollNumber;

  const FilmPhotoEntry({
    required this.id,
    required this.capturedAt,
    required this.metadata,
    required this.recipe,
    required this.frameSettings,
    required this.originalPath,
    required this.processedPath,
    this.framedPath,
    this.rawPath,
    this.thumbnailPath,
    this.rawFallbackReason,
    required this.width,
    required this.height,
    this.favourite = false,
    this.frameNumber = 1,
    this.rollNumber = 1,
  });

  /// The best file to display in the gallery (framed if present, else processed).
  String get displayPath => framedPath ?? processedPath;

  bool get hasRaw => rawPath != null && File(rawPath!).existsSync();
  bool get hasOriginal => File(originalPath).existsSync();

  FilmPhotoEntry copyWith({
    FilmRecipe? recipe,
    FrameSettings? frameSettings,
    String? processedPath,
    Object? framedPath = _keep,
    Object? thumbnailPath = _keep,
    int? width,
    int? height,
    bool? favourite,
  }) =>
      FilmPhotoEntry(
        id: id,
        capturedAt: capturedAt,
        metadata: metadata,
        recipe: recipe ?? this.recipe,
        frameSettings: frameSettings ?? this.frameSettings,
        originalPath: originalPath,
        processedPath: processedPath ?? this.processedPath,
        framedPath: identical(framedPath, _keep) ? this.framedPath : framedPath as String?,
        rawPath: rawPath,
        thumbnailPath: identical(thumbnailPath, _keep)
            ? this.thumbnailPath
            : thumbnailPath as String?,
        rawFallbackReason: rawFallbackReason,
        width: width ?? this.width,
        height: height ?? this.height,
        favourite: favourite ?? this.favourite,
        frameNumber: frameNumber,
        rollNumber: rollNumber,
      );

  static const Object _keep = Object();

  Map<String, dynamic> toJson() => {
        'id': id,
        'capturedAt': capturedAt.toIso8601String(),
        'metadata': metadata.toJson(),
        'recipe': recipe.toJson(),
        'frameSettings': frameSettings.toJson(),
        'originalPath': originalPath,
        'processedPath': processedPath,
        if (framedPath != null) 'framedPath': framedPath,
        if (rawPath != null) 'rawPath': rawPath,
        if (thumbnailPath != null) 'thumbnailPath': thumbnailPath,
        if (rawFallbackReason != null) 'rawFallbackReason': rawFallbackReason,
        'width': width,
        'height': height,
        'favourite': favourite,
        'frameNumber': frameNumber,
        'rollNumber': rollNumber,
      };

  factory FilmPhotoEntry.fromJson(Map<String, dynamic> j) => FilmPhotoEntry(
        id: j['id'] as String,
        capturedAt: DateTime.tryParse((j['capturedAt'] as String?) ?? '') ??
            DateTime.now(),
        metadata: CaptureMetadata.fromJson(
            (j['metadata'] as Map<String, dynamic>?) ?? const {}),
        recipe: FilmRecipe.fromJson(
            (j['recipe'] as Map<String, dynamic>?) ?? const {}),
        frameSettings: FrameSettings.fromJson(
            j['frameSettings'] as Map<String, dynamic>?),
        originalPath: j['originalPath'] as String,
        processedPath: j['processedPath'] as String,
        framedPath: j['framedPath'] as String?,
        rawPath: j['rawPath'] as String?,
        thumbnailPath: j['thumbnailPath'] as String?,
        rawFallbackReason: j['rawFallbackReason'] as String?,
        width: (j['width'] as num?)?.toInt() ?? 0,
        height: (j['height'] as num?)?.toInt() ?? 0,
        favourite: j['favourite'] == true,
        frameNumber: (j['frameNumber'] as num?)?.toInt() ?? 1,
        rollNumber: (j['rollNumber'] as num?)?.toInt() ?? 1,
      );
}

/// Manages the local Film Roll database and photo storage directories.
class FilmRollStore extends ChangeNotifier {
  final Directory rootDir;
  final List<FilmPhotoEntry> _entries = [];
  int _nextFrameCounter = 1;
  int _currentRollNumber = 1;
  int _currentRollExposures = 0;

  FilmRollStore(this.rootDir);

  Directory get photosDir => Directory('${rootDir.path}/photos');
  Directory get thumbsDir => Directory('${rootDir.path}/thumbs');
  File get _indexFile => File('${rootDir.path}/film_roll.json');

  List<FilmPhotoEntry> get entries => List.unmodifiable(_entries);
  FilmPhotoEntry? get latest => _entries.isEmpty ? null : _entries.first;
  int get currentRollNumber => _currentRollNumber;
  int get currentRollExposures => _currentRollExposures;
  int get nextFrameNumber => _nextFrameCounter;

  Future<void> init() async {
    await photosDir.create(recursive: true);
    await thumbsDir.create(recursive: true);
    if (await _indexFile.exists()) {
      try {
        final raw = jsonDecode(await _indexFile.readAsString());
        if (raw is Map<String, dynamic>) {
          _nextFrameCounter = (raw['nextFrameCounter'] as num?)?.toInt() ?? 1;
          _currentRollNumber = (raw['currentRollNumber'] as num?)?.toInt() ?? 1;
          _currentRollExposures = (raw['currentRollExposures'] as num?)?.toInt() ?? 0;
          final list = raw['entries'];
          if (list is List) {
            _entries
              ..clear()
              ..addAll(list
                  .whereType<Map<String, dynamic>>()
                  .map(FilmPhotoEntry.fromJson)
                  .where((e) => File(e.displayPath).existsSync()));
          }
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _persist() async {
    final payload = {
      'schema': 1,
      'nextFrameCounter': _nextFrameCounter,
      'currentRollNumber': _currentRollNumber,
      'currentRollExposures': _currentRollExposures,
      'entries': _entries.map((e) => e.toJson()).toList(),
    };
    await _indexFile.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
  }

  Future<void> addEntry(FilmPhotoEntry entry, {int? virtualRollLimit}) async {
    _entries.insert(0, entry);
    _nextFrameCounter++;
    if (virtualRollLimit != null && virtualRollLimit > 0) {
      _currentRollExposures++;
      if (_currentRollExposures >= virtualRollLimit) {
        _currentRollNumber++;
        _currentRollExposures = 0;
      }
    }
    await _persist();
    notifyListeners();
  }

  Future<void> updateEntry(FilmPhotoEntry updated) async {
    final idx = _entries.indexWhere((e) => e.id == updated.id);
    if (idx < 0) return;
    _entries[idx] = updated;
    await _persist();
    notifyListeners();
  }

  Future<void> toggleFavourite(String id) async {
    final idx = _entries.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    _entries[idx] = _entries[idx].copyWith(favourite: !_entries[idx].favourite);
    await _persist();
    notifyListeners();
  }

  Future<void> deleteEntry(String id) async {
    final idx = _entries.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    final entry = _entries.removeAt(idx);
    for (final p in [
      entry.processedPath,
      entry.framedPath,
      entry.originalPath,
      entry.rawPath,
      entry.thumbnailPath,
    ]) {
      if (p != null) {
        final f = File(p);
        if (await f.exists()) {
          try {
            await f.delete();
          } catch (_) {}
        }
      }
    }
    await _persist();
    notifyListeners();
  }

  Future<void> loadNewRoll() async {
    _currentRollNumber++;
    _currentRollExposures = 0;
    await _persist();
    notifyListeners();
  }

  List<FilmPhotoEntry> filtered({
    String? recipeBaseProfileId,
    bool favouritesOnly = false,
  }) =>
      _entries.where((e) {
        if (favouritesOnly && !e.favourite) return false;
        if (recipeBaseProfileId != null &&
            e.recipe.baseProfileId != recipeBaseProfileId) {
          return false;
        }
        return true;
      }).toList(growable: false);
}
