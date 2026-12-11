import '../catalog/film_data.dart';
import 'film_profile.dart';

/// A real stock's identity is separate from its original STILL interpretation.
class FilmStock {
  final Map<String, dynamic> data;
  FilmStock(this.data);
  String get id => data['id'] as String;
  String get name => '${data['manufacturer']} ${data['name']}';
  String get manufacturer => data['manufacturer'] as String;
  String get category => data['category'] as String;
  List<String> get formats => List<String>.from(data['formats']);
  int get iso => data['iso'] as int;
  bool get mono => data['mono'] as bool;
  String get description => data['description'] as String;
  String get bestFor => data['bestFor'] as String;
  List<String> get references => List<String>.from(data['references']);

  FilmProfile toProfile() {
    final r = Map<String, dynamic>.from(data['rendering']);
    double n(String k) => (r[k] as num).toDouble();
    final c = n('contrast');
    final black = n('black');
    final purple = name.contains('Purple');
    final turquoise = name.contains('Turquoise');
    final redscale = name.contains('Redscale');
    return FilmProfile(
      id: id,
      name: name,
      shortName: data['name'] as String,
      collection: 'Film stocks · $category',
      inspiredBy: 'Original STILL interpretation of $name. ${references.first}',
      description: '$description $bestFor.',
      mono: mono,
      saturation: n('saturation'),
      wbBiasMired: n('warmth'),
      curve: [
        [0, black],
        [.18, (.18 - (c - 1) * .18).clamp(.01, .35)],
        [.5, .5],
        [.82, (.82 + (c - 1) * .15).clamp(.65, .98)],
        [1, 1],
      ],
      highlightKnee: n('knee'),
      matrix: purple
          ? const [1, 0, 0, 0, .25, .75, 0, .8, .2]
          : turquoise
          ? const [.1, .8, .1, .7, .1, .2, .15, .1, .75]
          : redscale
          ? const [.8, .2, 0, .55, .4, .05, .6, .35, .05]
          : FilmProfile.mx([
              1.025,
              -.015,
              -.01,
              -.01,
              1.025,
              -.015,
              -.01,
              -.02,
              1.03,
            ]),
      bands: [
        HueBand(
          Hue.green,
          hueShift: n('greenShift'),
          satMul: .9 + n('saturation') * .1,
        ),
        HueBand(Hue.red, satMul: .95 + n('saturation') * .05),
      ],
      monoMix: [n('redWeight'), .85 - n('redWeight'), .15],
      skinProtect: c < 1 ? .8 : .45,
      grain: n('grain'),
      grainSize: n('grainSize'),
      halation: n('halation'),
      bloom: n('bloom'),
      sharpness: (48 - n('grain') * .35).clamp(15, 55),
      clarity: (c - 1) * 30,
      vignette: 8,
    );
  }
}

class FilmStockCatalog {
  static final all = (filmCatalogData['stocks'] as List)
      .map((d) => FilmStock(Map<String, dynamic>.from(d as Map)))
      .toList(growable: false);
  static final byId = {for (final s in all) s.id: s};
  static final profiles = all.map((s) => s.toProfile()).toList(growable: false);
}
