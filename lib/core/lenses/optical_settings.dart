/// Versioned, portable rendering intent. Physical camera metadata is separate.
class OpticalSettings {
  final String lensId, family;
  final double strength, focusX, focusY, focusRadius, angle, equivalent;
  const OpticalSettings({
    this.lensId = '',
    this.family = 'standard',
    this.strength = 0,
    this.focusX = .5,
    this.focusY = .5,
    this.focusRadius = .28,
    this.angle = 0,
    this.equivalent = 0,
  });
  OpticalSettings copyWith({
    String? lensId,
    String? family,
    double? strength,
    double? focusX,
    double? focusY,
    double? focusRadius,
    double? angle,
    double? equivalent,
  }) => OpticalSettings(
    lensId: lensId ?? this.lensId,
    family: family ?? this.family,
    strength: strength ?? this.strength,
    focusX: focusX ?? this.focusX,
    focusY: focusY ?? this.focusY,
    focusRadius: focusRadius ?? this.focusRadius,
    angle: angle ?? this.angle,
    equivalent: equivalent ?? this.equivalent,
  );
  Map<String, dynamic> toJson() => {
    'version': 1,
    'lensId': lensId,
    'family': family,
    'strength': strength,
    'focusX': focusX,
    'focusY': focusY,
    'focusRadius': focusRadius,
    'angle': angle,
    'equivalent': equivalent,
  };
  factory OpticalSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const OpticalSettings();
    double d(String k, double v, double lo, double hi) =>
        ((j[k] as num?)?.toDouble() ?? v).clamp(lo, hi);
    return OpticalSettings(
      lensId: j['lensId'] as String? ?? '',
      family: j['family'] as String? ?? 'standard',
      strength: d('strength', 0, 0, 1),
      focusX: d('focusX', .5, 0, 1),
      focusY: d('focusY', .5, 0, 1),
      focusRadius: d('focusRadius', .28, .05, 1),
      angle: d('angle', 0, -3.15, 3.15),
      equivalent: d('equivalent', 0, 0, 2000),
    );
  }
}
