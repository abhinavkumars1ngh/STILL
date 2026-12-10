
enum FrameStyle {
  nordicSignature('Nordic Signature', 'NORDIC'),
  analogueDateBack('Analogue Date Back', 'DATE'),
  editorial('Editorial Frame', 'EDITORIAL'),
  contactSheet('Contact Sheet', 'CONTACT'),
  instantPrint('Instant Print', 'INSTANT'),
  clean('Clean Capture', 'CLEAN');

  final String label;
  final String shortLabel;
  const FrameStyle(this.label, this.shortLabel);

  static FrameStyle fromId(String? id) =>
      FrameStyle.values.firstWhere((s) => s.name == id, orElse: () => FrameStyle.clean);
}

enum StampFormat {
  ymd2("'26 12 10"),
  mdy("DEC 10 '26"),
  dmy('10.12.2026');

  final String example;
  const StampFormat(this.example);
  static StampFormat fromId(String? id) =>
      StampFormat.values.firstWhere((s) => s.name == id, orElse: () => StampFormat.ymd2);
}

enum StampCorner { topLeft, topRight, bottomLeft, bottomRight }

enum FrameFont { serif, mono, sans }

/// Date-back stamp configuration (Style B). Also usable as an overlay on top of
/// any other frame style when [enabled].
class DateStampSettings {
  final bool enabled;
  final StampFormat format;
  final bool withTime;
  final bool twoDigitYear;
  final StampCorner corner;
  final double opacity; // 0.1..1
  final int color; // ARGB
  final double size; // fraction of short side (0.02..0.06)
  final double glow; // 0..1

  const DateStampSettings({
    this.enabled = false,
    this.format = StampFormat.ymd2,
    this.withTime = false,
    this.twoDigitYear = true,
    this.corner = StampCorner.bottomRight,
    this.opacity = 0.9,
    this.color = 0xFFFF8A1F,
    this.size = 0.032,
    this.glow = 0.6,
  });

  DateStampSettings copyWith({
    bool? enabled,
    StampFormat? format,
    bool? withTime,
    bool? twoDigitYear,
    StampCorner? corner,
    double? opacity,
    int? color,
    double? size,
    double? glow,
  }) =>
      DateStampSettings(
        enabled: enabled ?? this.enabled,
        format: format ?? this.format,
        withTime: withTime ?? this.withTime,
        twoDigitYear: twoDigitYear ?? this.twoDigitYear,
        corner: corner ?? this.corner,
        opacity: opacity ?? this.opacity,
        color: color ?? this.color,
        size: size ?? this.size,
        glow: glow ?? this.glow,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'format': format.name,
        'withTime': withTime,
        'twoDigitYear': twoDigitYear,
        'corner': corner.name,
        'opacity': opacity,
        'color': color,
        'size': size,
        'glow': glow,
      };

  factory DateStampSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const DateStampSettings();
    const d = DateStampSettings();
    return DateStampSettings(
      enabled: j['enabled'] as bool? ?? d.enabled,
      format: StampFormat.fromId(j['format'] as String?),
      withTime: j['withTime'] as bool? ?? d.withTime,
      twoDigitYear: j['twoDigitYear'] as bool? ?? d.twoDigitYear,
      corner: StampCorner.values.firstWhere((c) => c.name == j['corner'], orElse: () => d.corner),
      opacity: (j['opacity'] as num?)?.toDouble() ?? d.opacity,
      color: (j['color'] as num?)?.toInt() ?? d.color,
      size: (j['size'] as num?)?.toDouble() ?? d.size,
      glow: (j['glow'] as num?)?.toDouble() ?? d.glow,
    );
  }
}

/// Everything needed to render a frame/border around (or onto) a photograph.
class FrameSettings {
  final FrameStyle style;
  final DateStampSettings stamp;
  final String signature; // photographer name / STILL.
  final String styleLabel; // e.g. "FUJIFILM X100VI STYLE" (never claims real device)
  final String title; // editorial title
  final String caption; // editorial / instant caption
  final double borderScale; // 0.5..2.0 multiplier of the style's default border
  final double spacing; // 0.5..2.0 multiplier of inner text spacing
  final double textScale; // 0.6..1.8
  final FrameFont font;
  final int? backgroundColor; // ARGB override; null = style default
  final int? textColor; // ARGB override
  final bool showDate;
  final bool showExposure;
  final bool showRecipe; // contact sheet / editorial
  final bool showStyleLabel;
  final bool filmEdge; // contact sheet strip details

  const FrameSettings({
    this.style = FrameStyle.clean,
    this.stamp = const DateStampSettings(),
    this.signature = 'STILL.',
    this.styleLabel = '',
    this.title = '',
    this.caption = '',
    this.borderScale = 1.0,
    this.spacing = 1.0,
    this.textScale = 1.0,
    this.font = FrameFont.serif,
    this.backgroundColor,
    this.textColor,
    this.showDate = true,
    this.showExposure = true,
    this.showRecipe = true,
    this.showStyleLabel = true,
    this.filmEdge = true,
  });

  FrameSettings copyWith({
    FrameStyle? style,
    DateStampSettings? stamp,
    String? signature,
    String? styleLabel,
    String? title,
    String? caption,
    double? borderScale,
    double? spacing,
    double? textScale,
    FrameFont? font,
    Object? backgroundColor = _keep,
    Object? textColor = _keep,
    bool? showDate,
    bool? showExposure,
    bool? showRecipe,
    bool? showStyleLabel,
    bool? filmEdge,
  }) =>
      FrameSettings(
        style: style ?? this.style,
        stamp: stamp ?? this.stamp,
        signature: signature ?? this.signature,
        styleLabel: styleLabel ?? this.styleLabel,
        title: title ?? this.title,
        caption: caption ?? this.caption,
        borderScale: borderScale ?? this.borderScale,
        spacing: spacing ?? this.spacing,
        textScale: textScale ?? this.textScale,
        font: font ?? this.font,
        backgroundColor: identical(backgroundColor, _keep) ? this.backgroundColor : backgroundColor as int?,
        textColor: identical(textColor, _keep) ? this.textColor : textColor as int?,
        showDate: showDate ?? this.showDate,
        showExposure: showExposure ?? this.showExposure,
        showRecipe: showRecipe ?? this.showRecipe,
        showStyleLabel: showStyleLabel ?? this.showStyleLabel,
        filmEdge: filmEdge ?? this.filmEdge,
      );

  static const Object _keep = Object();

  bool get isClean => style == FrameStyle.clean && !stamp.enabled;

  Map<String, dynamic> toJson() => {
        'style': style.name,
        'stamp': stamp.toJson(),
        'signature': signature,
        if (styleLabel.isNotEmpty) 'styleLabel': styleLabel,
        'title': title,
        'caption': caption,
        'borderScale': borderScale,
        'spacing': spacing,
        'textScale': textScale,
        'font': font.name,
        if (backgroundColor != null) 'backgroundColor': backgroundColor,
        if (textColor != null) 'textColor': textColor,
        'showDate': showDate,
        'showExposure': showExposure,
        'showRecipe': showRecipe,
        'showStyleLabel': showStyleLabel,
        'filmEdge': filmEdge,
      };

  factory FrameSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const FrameSettings();
    const d = FrameSettings();
    return FrameSettings(
      style: FrameStyle.fromId(j['style'] as String?),
      stamp: DateStampSettings.fromJson(j['stamp'] as Map<String, dynamic>?),
      signature: j['signature'] as String? ?? d.signature,
      styleLabel: j['styleLabel'] as String? ?? '',
      title: j['title'] as String? ?? '',
      caption: j['caption'] as String? ?? '',
      borderScale: (j['borderScale'] as num?)?.toDouble() ?? 1.0,
      spacing: (j['spacing'] as num?)?.toDouble() ?? 1.0,
      textScale: (j['textScale'] as num?)?.toDouble() ?? 1.0,
      font: FrameFont.values.firstWhere((f) => f.name == j['font'], orElse: () => FrameFont.serif),
      backgroundColor: (j['backgroundColor'] as num?)?.toInt(),
      textColor: (j['textColor'] as num?)?.toInt(),
      showDate: j['showDate'] as bool? ?? true,
      showExposure: j['showExposure'] as bool? ?? true,
      showRecipe: j['showRecipe'] as bool? ?? true,
      showStyleLabel: j['showStyleLabel'] as bool? ?? true,
      filmEdge: j['filmEdge'] as bool? ?? true,
    );
  }
}
