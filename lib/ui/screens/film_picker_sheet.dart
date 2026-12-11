import 'package:flutter/material.dart';
import '../../core/camera/capture_controller.dart';
import '../../core/camera_profiles/camera_profile.dart';
import '../../core/film/film_stock.dart';
import '../../core/film/film_profile.dart';
import '../theme/still_theme.dart';
import '../widgets/film_sample_preview.dart';

class FilmPickerSheet extends StatefulWidget {
  final CameraController controller;
  const FilmPickerSheet({super.key, required this.controller});
  @override
  State<FilmPickerSheet> createState() => _FilmPickerState();
}

class _FilmPickerState extends State<FilmPickerSheet> {
  String query = '',
      category = 'All',
      manufacturer = 'All',
      format = 'All',
      speed = 'All',
      colour = 'All',
      list = 'All';
  String sampleAsset = FilmSampleCache.asset;
  bool extended = false;
  FilmProfile? compare;
  CameraController get c => widget.controller;
  @override
  Widget build(BuildContext context) {
    final camera = c.activeCamera;
    final digital = camera.category != CameraCategory.analogue;
    final films = camera.compatibleFilms.where((f) {
      final stock = FilmStockCatalog.byId[f.id];
      if (digital && !extended && stock != null) return false;
      if (!('${f.name} ${f.description} ${stock?.iso ?? ''}')
          .toLowerCase()
          .contains(query.toLowerCase())) {
        return false;
      }
      if (category != 'All' && stock?.category != category) return false;
      if (manufacturer != 'All' && stock?.manufacturer != manufacturer) {
        return false;
      }
      if (format != 'All' && !(stock?.formats.contains(format) ?? false)) {
        return false;
      }
      if (speed != 'All' &&
          (stock == null ||
              (speed == 'Low ≤100'
                  ? stock.iso > 100
                  : speed == 'Medium 125–400'
                  ? (stock.iso <= 100 || stock.iso > 400)
                  : stock.iso <= 400))) {
        return false;
      }
      if (colour == 'Colour' && f.mono || colour == 'B&W' && !f.mono) {
        return false;
      }
      if (list == 'Favourites' && !c.favoriteFilms.contains(f.id)) return false;
      if (list == 'Recent' && !c.recentFilms.contains(f.id)) return false;
      if (list == 'Recommended' &&
          !(camera.compatibleFilmIds.contains(f.id) ||
              (stock?.iso ?? 0) >= 100 && (stock?.iso ?? 1000) <= 400)) {
        return false;
      }
      return true;
    }).toList();
    if (list == 'Recent') {
      films.sort(
        (a, b) =>
            c.recentFilms.indexOf(a.id).compareTo(c.recentFilms.indexOf(b.id)),
      );
    }
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .88,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'FILM LIBRARY · ${camera.modelName}',
                      style: const TextStyle(color: StillColors.amber),
                    ),
                  ),
                  if (digital)
                    TextButton(
                      onPressed: () => setState(() => extended = !extended),
                      child: Text(
                        extended ? 'Extended library' : 'Native profiles',
                      ),
                    ),
                ],
              ),
            ),
            if (extended)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Film-stock interpretations on a digital reference body',
                  style: TextStyle(fontSize: 11),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Search film, ISO or character',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => query = v),
              ),
            ),
            SizedBox(
              height: 45,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _filter('Category', category, [
                    'All',
                    ...FilmStockCatalog.all.map((s) => s.category).toSet(),
                  ], (v) => category = v),
                  _filter('Maker', manufacturer, [
                    'All',
                    ...FilmStockCatalog.all.map((s) => s.manufacturer).toSet(),
                  ], (v) => manufacturer = v),
                  _filter('Colour', colour, [
                    'All',
                    'Colour',
                    'B&W',
                  ], (v) => colour = v),
                  _filter('Format', format, [
                    'All',
                    '135',
                    '120',
                    '220',
                  ], (v) => format = v),
                  _filter('ISO', speed, [
                    'All',
                    'Low ≤100',
                    'Medium 125–400',
                    'High >400',
                  ], (v) => speed = v),
                  _filter('Browse', list, [
                    'All',
                    'Recommended',
                    'Favourites',
                    'Recent',
                  ], (v) => list = v),
                ],
              ),
            ),
            SizedBox(
              height: 38,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children:
                    {
                          'Landscape': FilmSampleCache.asset,
                          'Portrait': 'assets/samples/portrait.png',
                          'Night': 'assets/samples/night_launch.jpg',
                        }.entries
                        .map(
                          (e) => TextButton(
                            onPressed: () =>
                                setState(() => sampleAsset = e.value),
                            child: Text(
                              e.key,
                              style: TextStyle(
                                color: sampleAsset == e.value
                                    ? StillColors.amber
                                    : StillColors.mutedSilver,
                              ),
                            ),
                          ),
                        )
                        .toList(),
              ),
            ),
            if (compare != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  'Compare ${compare!.name}: tap the compare icon on another film.',
                ),
              ),
            Expanded(
              child: films.isEmpty
                  ? const Center(
                      child: Text('No compatible films match these filters.'),
                    )
                  : ListView.builder(
                      itemCount: films.length,
                      itemBuilder: (ctx, i) {
                        final film = films[i],
                            stock = FilmStockCatalog.byId[films[i].id];
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Material(
                            color: StillColors.graphite,
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                              onTap: () async {
                                await c.selectFilm(film);
                                if (ctx.mounted) Navigator.pop(ctx);
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Row(
                                  children: [
                                    FilmSampleThumbnail(
                                      camera: camera,
                                      film: film,
                                      sampleAsset: sampleAsset,
                                      width: 80,
                                      height: 60,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            film.name,
                                            style: TextStyle(
                                              color: film.id == c.activeFilm.id
                                                  ? StillColors.amber
                                                  : StillColors.ivory,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (stock != null)
                                            Text(
                                              '${stock.category} · ISO ${stock.iso} · ${stock.formats.join('/')} · ${stock.data['process']}',
                                              style: const TextStyle(
                                                fontSize: 10,
                                                color: StillColors.mutedSilver,
                                              ),
                                            ),
                                          Text(
                                            film.description,
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11,
                                            ),
                                          ),
                                          Row(
                                            children: [
                                              IconButton(
                                                tooltip: 'Favourite',
                                                visualDensity:
                                                    VisualDensity.compact,
                                                onPressed: () async {
                                                  await c.toggleFavoriteFilm(
                                                    film.id,
                                                  );
                                                  if (mounted) setState(() {});
                                                },
                                                icon: Icon(
                                                  c.favoriteFilms.contains(
                                                        film.id,
                                                      )
                                                      ? Icons.star
                                                      : Icons.star_border,
                                                  size: 18,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip:
                                                    'Compare on same scene',
                                                visualDensity:
                                                    VisualDensity.compact,
                                                onPressed: () => _compare(film),
                                                icon: const Icon(
                                                  Icons.compare,
                                                  size: 18,
                                                ),
                                              ),
                                              if (stock != null)
                                                IconButton(
                                                  tooltip: 'Stock reference',
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  onPressed: () => showDialog(
                                                    context: context,
                                                    builder: (ctx) => AlertDialog(
                                                      title: Text(stock.name),
                                                      content: SingleChildScrollView(
                                                        child: SelectableText(
                                                          '${stock.description}\n\n${stock.data['status']} · ${stock.data['balance']}\n${stock.references.join('\n')}\n\nOriginal artistic rendering; not a measured emulsion reproduction.',
                                                        ),
                                                      ),
                                                      actions: [
                                                        TextButton(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                ctx,
                                                              ),
                                                          child: const Text(
                                                            'Close',
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  icon: const Icon(
                                                    Icons.info_outline,
                                                    size: 18,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filter(
    String title,
    String value,
    List<String> values,
    void Function(String) change,
  ) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: PopupMenuButton<String>(
      onSelected: (v) => setState(() => change(v)),
      itemBuilder: (_) =>
          values.map((v) => PopupMenuItem(value: v, child: Text(v))).toList(),
      child: Chip(label: Text('$title: $value')),
    ),
  );
  void _compare(FilmProfile film) {
    if (compare == null) {
      setState(() => compare = film);
      return;
    }
    final first = compare!;
    setState(() => compare = null);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('SAME SCENE · TWO FILM INTERPRETATIONS'),
              const SizedBox(height: 16),
              Row(
                children: [
                  for (final f in [first, film])
                    Expanded(
                      child: Column(
                        children: [
                          Text(f.name, textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          FilmSampleThumbnail(
                            camera: c.activeCamera,
                            film: f,
                            sampleAsset: sampleAsset,
                            width: MediaQuery.sizeOf(ctx).width / 2 - 20,
                            height: 150,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Hold either image to see the original scene.'),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
