/// Monotone cubic (Fritsch–Carlson) tone curve through control points on
/// [0,1]². Monotone interpolation guarantees the curve never overshoots or
/// inverts tones, which matters for film-style S-curves.
class ToneCurve {
  final List<double> xs;
  final List<double> ys;
  late final List<double> _m;

  ToneCurve._(this.xs, this.ys) {
    _m = _tangents();
  }

  static final ToneCurve linear = ToneCurve.fromPoints(const [
    [0, 0],
    [1, 1]
  ]);

  factory ToneCurve.fromPoints(List<List<double>> pts) {
    final sorted = [...pts]..sort((a, b) => a[0].compareTo(b[0]));
    if (sorted.length < 2) {
      throw ArgumentError('A tone curve needs at least 2 points');
    }
    return ToneCurve._(
      sorted.map((p) => p[0].toDouble()).toList(growable: false),
      sorted.map((p) => p[1].toDouble()).toList(growable: false),
    );
  }

  List<double> _tangents() {
    final n = xs.length;
    final d = List<double>.filled(n - 1, 0);
    final m = List<double>.filled(n, 0);
    for (var i = 0; i < n - 1; i++) {
      final dx = xs[i + 1] - xs[i];
      d[i] = dx == 0 ? 0 : (ys[i + 1] - ys[i]) / dx;
    }
    m[0] = d[0];
    m[n - 1] = d[n - 2];
    for (var i = 1; i < n - 1; i++) {
      m[i] = d[i - 1] * d[i] <= 0 ? 0 : (d[i - 1] + d[i]) / 2;
    }
    for (var i = 0; i < n - 1; i++) {
      if (d[i] == 0) {
        m[i] = 0;
        m[i + 1] = 0;
      } else {
        final a = m[i] / d[i], b = m[i + 1] / d[i];
        final s = a * a + b * b;
        if (s > 9) {
          final t = 3 / _sqrt(s);
          m[i] = t * a * d[i];
          m[i + 1] = t * b * d[i];
        }
      }
    }
    return m;
  }

  static double _sqrt(double v) {
    var x = v;
    if (x <= 0) return 0;
    var g = x > 1 ? x / 2 : 1.0;
    for (var i = 0; i < 20; i++) {
      g = 0.5 * (g + x / g);
    }
    return g;
  }

  double eval(double x) {
    if (x <= xs.first) return ys.first + _m.first * (x - xs.first);
    if (x >= xs.last) return ys.last + _m.last * (x - xs.last);
    var lo = 0, hi = xs.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (xs[mid] <= x) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final h = xs[hi] - xs[lo];
    final t = (x - xs[lo]) / h;
    final t2 = t * t, t3 = t2 * t;
    final h00 = 2 * t3 - 3 * t2 + 1;
    final h10 = t3 - 2 * t2 + t;
    final h01 = -2 * t3 + 3 * t2;
    final h11 = t3 - t2;
    return h00 * ys[lo] + h10 * h * _m[lo] + h01 * ys[hi] + h11 * h * _m[hi];
  }

  /// Pre-computed 1D table for fast evaluation.
  List<double> toTable([int size = 1024]) =>
      List<double>.generate(size, (i) => eval(i / (size - 1)));

  List<List<double>> get points =>
      List.generate(xs.length, (i) => [xs[i], ys[i]]);
}
