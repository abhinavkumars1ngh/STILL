import 'film_stock.dart';

class Development {
  static const labels = {
    'normal': 'Normal development',
    'push1': 'Push +1 stop',
    'push2': 'Push +2 stops',
    'pull1': 'Pull −1 stop',
    'pull2': 'Pull −2 stops',
    'cross': 'Cross-process interpretation',
    'bleach': 'Bleach bypass interpretation',
    'redscale': 'Redscale interpretation',
  };
  static List<String> allowed(String id) {
    final s = FilmStockCatalog.byId[id];
    if (s == null) return ['normal'];
    return [
      'normal',
      'push1',
      'push2',
      'pull1',
      'pull2',
      if (!s.mono) ...['cross', 'bleach'],
      if (!s.mono && s.data['process'] == 'C-41') 'redscale',
    ];
  }
}
