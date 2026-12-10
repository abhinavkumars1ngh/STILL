/// Capture metadata as reported by the native camera layer. Fields that the
/// hardware did not report are null and are never invented in frames.
class CaptureMetadata {
  final double? iso;
  final double? exposureSeconds;
  final double? focalLengthMm;
  final double? focalLength35mm;
  final double? aperture;
  final double? exposureBias;
  final double? whiteBalanceKelvin;
  final bool flashFired;
  final String? lens;
  final String make;
  final String model;
  final String software;
  final String camera; // back | front
  final DateTime dateTime;
  final int exifOrientation;
  final bool mirrored;

  const CaptureMetadata({
    this.iso,
    this.exposureSeconds,
    this.focalLengthMm,
    this.focalLength35mm,
    this.aperture,
    this.exposureBias,
    this.whiteBalanceKelvin,
    this.flashFired = false,
    this.lens,
    this.make = '',
    this.model = '',
    this.software = 'STILL.',
    this.camera = 'back',
    required this.dateTime,
    this.exifOrientation = 1,
    this.mirrored = false,
  });

  factory CaptureMetadata.fromNative(Map<dynamic, dynamic> m) {
    double? d(String k) => (m[k] as num?)?.toDouble();
    return CaptureMetadata(
      iso: d('iso'),
      exposureSeconds: d('exposureSeconds'),
      focalLengthMm: d('focalLengthMm'),
      focalLength35mm: d('focalLength35mm'),
      aperture: d('aperture'),
      exposureBias: d('exposureBias'),
      whiteBalanceKelvin: d('whiteBalanceKelvin'),
      flashFired: m['flashFired'] == true,
      lens: m['lens'] as String?,
      make: (m['make'] as String?) ?? '',
      model: (m['model'] as String?) ?? '',
      software: (m['software'] as String?) ?? 'STILL.',
      camera: (m['camera'] as String?) ?? 'back',
      dateTime: DateTime.tryParse((m['dateTimeOriginal'] as String?) ?? '') ?? DateTime.now(),
      exifOrientation: (m['exifOrientation'] as num?)?.toInt() ?? 1,
      mirrored: m['mirrored'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        if (iso != null) 'iso': iso,
        if (exposureSeconds != null) 'exposureSeconds': exposureSeconds,
        if (focalLengthMm != null) 'focalLengthMm': focalLengthMm,
        if (focalLength35mm != null) 'focalLength35mm': focalLength35mm,
        if (aperture != null) 'aperture': aperture,
        if (exposureBias != null) 'exposureBias': exposureBias,
        if (whiteBalanceKelvin != null) 'whiteBalanceKelvin': whiteBalanceKelvin,
        'flashFired': flashFired,
        if (lens != null) 'lens': lens,
        'make': make,
        'model': model,
        'software': software,
        'camera': camera,
        'dateTimeOriginal': dateTime.toIso8601String(),
        'exifOrientation': exifOrientation,
        'mirrored': mirrored,
      };

  factory CaptureMetadata.fromJson(Map<String, dynamic> j) =>
      CaptureMetadata.fromNative(j);
}

/// Formatting helpers for frames, date stamps and the film roll.
class MetaFormat {
  const MetaFormat._();

  static const months = [
    'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
    'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'
  ];

  static String two(int v) => v.toString().padLeft(2, '0');

  /// "10 DEC 2026"
  static String longDate(DateTime d) => '${two(d.day)} ${months[d.month - 1]} ${d.year}';

  /// 28mm — uses 35mm-equivalent when available (what photographers quote),
  /// otherwise the physical focal length.
  static String? focal(CaptureMetadata m) {
    final f = m.focalLength35mm ?? m.focalLengthMm;
    if (f == null || f <= 0) return null;
    return '${f.round()}mm';
  }

  static String? aperture(CaptureMetadata m) {
    final a = m.aperture;
    if (a == null || a <= 0) return null;
    final s = a.toStringAsFixed(1);
    return 'f/${s.endsWith('.0') && a >= 10 ? s.substring(0, s.length - 2) : s}';
  }

  static String? isoText(CaptureMetadata m) {
    final i = m.iso;
    if (i == null || i <= 0) return null;
    return 'ISO ${i.round()}';
  }

  /// 1/250s, 0.5s, 2s
  static String? shutter(CaptureMetadata m) => shutterSeconds(m.exposureSeconds);

  static String? shutterSeconds(double? s) {
    if (s == null || s <= 0) return null;
    if (s >= 1) {
      final r = s.round();
      return (s - r).abs() < 0.05 ? '${r}s' : '${s.toStringAsFixed(1)}s';
    }
    if (s >= 0.4) return '${s.toStringAsFixed(1)}s';
    return '1/${(1 / s).round()}s';
  }

  /// "28mm · f/1.8 · ISO 100 · 1/250s" — only fields actually reported.
  static String exposureLine(CaptureMetadata m, {String sep = ' · '}) =>
      [focal(m), aperture(m), isoText(m), shutter(m)].whereType<String>().join(sep);

  /// Short strip variant for the viewfinder shutter text.
  static String shutterShort(double? s) => shutterSeconds(s)?.replaceAll('s', '') ?? '—';
}
